// Outbound-only, versioned, bounded JSON. No additional sampling or worker.
use crate::protocol::{self,Snapshot,CableReading,CableReadings};
use std::{fmt::Write as _,net::{Ipv4Addr,SocketAddrV4,UdpSocket},time::{Duration,Instant}};
pub const GROUP:Ipv4Addr=Ipv4Addr::new(239,255,77,77);
pub const PORT:u16=47777;
pub const MAX_PACKET:usize=768;
#[derive(Clone,Debug)]
pub struct Settings {
    pub enabled:bool,pub group:Ipv4Addr,pub port:u16,pub interface:Option<Ipv4Addr>,
}
impl Default for Settings{
    fn default()->Self{Self{enabled:true,group:GROUP,port:PORT,interface:None}}
}
pub fn parse_group(value:&str)->Result<Ipv4Addr,String>{
    let a=value.parse::<Ipv4Addr>().map_err(|_|"Invalid multicast_address".to_string())?;
    if a.octets()[0]!=239{return Err("multicast_address must be within administratively scoped 239.0.0.0/8".into())}Ok(a)
}
pub fn parse_port(value:&str)->Result<u16,String>{
    let p=value.parse::<u16>().map_err(|_|"Invalid multicast_port".to_string())?;
    if p<1024{return Err("multicast_port must be 1024..65535".into())}Ok(p)
}
pub fn parse_interface(v:&str)->Result<Option<Ipv4Addr>,String>{
    if v.is_empty(){return Ok(None)}
    let a=v.parse::<Ipv4Addr>().map_err(|_|"Invalid multicast_interface IPv4 address".to_string())?;
    if a.is_unspecified()||a.is_multicast()||a.is_broadcast(){return Err("multicast_interface must be a local unicast IPv4 address or blank".into())}Ok(Some(a))
}
pub fn hex(bytes:&[u8])->String {
    let mut s=String::with_capacity(bytes.len()*2);for b in bytes{let _=write!(s,"{b:02x}");}s
}
// Canonical wire order, deliberately plain printable ASCII with no JSON
// escapes in the strings. Firmware's bounded parser validates this schema.
fn name(out:&mut String,s:&str,max:usize){
    out.push('"');for c in s.chars().filter(|c|c.is_ascii()&&!c.is_ascii_control()&&*c!='"'&&*c!='\\').take(max){out.push(c);}out.push('"');
}
fn numeric(out:&mut String,v:Option<u64>){match v{Some(n)=>{let _=write!(out,"{n}");},None=>out.push_str("null")}}
fn kib(v:Option<f64>)->Option<u64>{protocol::valid(v,1e6).map(|v|(v*1024.0).round() as u64)}
pub fn encode(out:&mut String,id:&str,session:&str,seq:u32,utc_ms:Option<u64>,hostname:&str,s:&Snapshot,cables:Option<CableReadings>)->bool{
    out.clear();
    let is_hex=|v:&str,n:usize|v.len()==n&&v.bytes().all(|b|b.is_ascii_digit()||(b'a'..=b'f').contains(&b))&&v.bytes().any(|b|b!=b'0');
    if !is_hex(id,32)||!is_hex(session,16){return false}
    let _=write!(out,"{{\"v\":1,\"id\":\"{id}\",\"session\":\"{session}\",\"seq\":{seq},\"utc_ms\":");
    numeric(out,utc_ms.filter(|t|*t>=1577836800000&&*t<4102444800000));
    out.push_str(",\"name\":");name(out,if hostname.is_empty(){"PC"}else{hostname},36);
    out.push_str(",\"cpu\":");name(out,&s.cpu_name,80);
    out.push_str(",\"gpu\":");name(out,&s.gpu_name,80);
    let _=write!(out,",\"cv\":{},\"gv\":{},\"values\":[",s.cpu_vendor as u8,protocol::gpu_vendor(&s.gpu_name) as u8);
    let p=protocol::hid_packet(s,seq as u8);
    for i in 0..6{
        if i>0{out.push(',');}
        numeric(out,if p[3]&(1<<i)!=0{Some(u16::from_le_bytes([p[5+i*2],p[6+i*2]]) as u64)}else{None});
    }
    let mut faults=0u8;
    for (i,c) in cables.unwrap_or([CableReading::Missing;2]).into_iter().enumerate(){
        out.push(',');
        match c {CableReading::Temp(t) if t<=1500=>numeric(out,Some(t as u64)),CableReading::Fault=>{faults|=1<<i;numeric(out,None)},_=>numeric(out,None)}
    }
    let _=write!(out,"],\"faults\":{faults},\"down_kib_s\":");
    numeric(out,kib(s.down));out.push_str(",\"up_kib_s\":");numeric(out,kib(s.up));out.push('}');
    out.len()<=MAX_PACKET
}
#[cfg(all(windows,target_arch="x86_64"))]
mod native {
    use super::*;
    use std::{ffi::c_void,io,ptr,os::windows::io::AsRawSocket};
    type Raw=*mut c_void;
    #[link(name="bcrypt")]
    extern "system"{fn BCryptGenRandom(alg:Raw,p:*mut u8,len:u32,flags:u32)->i32;}
    #[link(name="advapi32")]
    extern "system"{
        fn RegOpenKeyExW(key:Raw,sub:*const u16,options:u32,access:u32,out:*mut Raw)->i32;
        fn RegCreateKeyExW(key:Raw,sub:*const u16,reserved:u32,class:*mut u16,options:u32,access:u32,security:Raw,out:*mut Raw,disposition:*mut u32)->i32;
        fn RegQueryValueExW(key:Raw,name:*const u16,reserved:Raw,kind:*mut u32,data:*mut u8,len:*mut u32)->i32;
        fn RegSetValueExW(key:Raw,name:*const u16,reserved:u32,kind:u32,data:*const u8,len:u32)->i32;
        fn RegCloseKey(key:Raw)->i32;
    }
    #[link(name="ws2_32")]
    extern "system"{
        fn setsockopt(s:usize,level:i32,optname:i32,optval:*const i8,optlen:i32)->i32;
        fn WSAGetLastError()->i32;
    }
    fn wide(s:&str)->Vec<u16>{s.encode_utf16().chain(Some(0)).collect()}
    fn random<const N:usize>()->Result<[u8;N],String>{
        let mut bytes=[0u8;N];
        let r=unsafe{BCryptGenRandom(ptr::null_mut(),bytes.as_mut_ptr(),N as u32,2)};
        if r<0||bytes.iter().all(|&b|b==0){return Err(format!("BCryptGenRandom failed: {r}"))}Ok(bytes)
    }
    struct Key(Raw);
    impl Drop for Key{fn drop(&mut self){unsafe{RegCloseKey(self.0);}}}
    fn read_machine_id()->Result<String,String>{
        // Registry location independent of the A/B installer slot. Never use
        // or broadcast Windows MachineGuid or a MAC address.
        let root=0x80000002u32 as i32 as isize as Raw;
        let path=wide(r"SOFTWARE\PCStatsSensorService\Multicast");
        let name=wide("SenderId");
        fn read(key:Raw,name:&[u16])->Result<Option<[u8;16]>,String>{
            let mut bytes=[0u8;16];let mut len=16u32;let mut kind=0u32;
            let r=unsafe{RegQueryValueExW(key,name.as_ptr(),ptr::null_mut(),&mut kind,bytes.as_mut_ptr(),&mut len)};
            if r==2{return Ok(None)}
            if r!=0||kind!=3||len!=16||bytes.iter().all(|&b|b==0){return Err(format!("Invalid or unreadable multicast SenderId (registry error {r}); not replacing it"))}Ok(Some(bytes))
        }
        let mut raw=ptr::null_mut();
        let open=unsafe{RegOpenKeyExW(root,path.as_ptr(),0,0x101,&mut raw)}; // query, 64-bit view
        if open==0{let k=Key(raw);if let Some(id)=read(k.0,&name)?{return Ok(hex(&id))}}
        else if open!=2{return Err(format!("Cannot read multicast registry key: {open}"))}
        let r=unsafe{RegCreateKeyExW(root,path.as_ptr(),0,ptr::null_mut(),0,0x103,ptr::null_mut(),&mut raw,ptr::null_mut())};
        if r!=0{return Err(format!("Cannot create multicast sender ID: {r}; run the installed service or an elevated console once"))}
        let key=Key(raw);
        if let Some(id)=read(key.0,&name)?{return Ok(hex(&id))}
        let id=random::<16>()?;
        let r=unsafe{RegSetValueExW(key.0,name.as_ptr(),0,3,id.as_ptr(),16)};
        if r!=0{return Err(format!("Cannot persist multicast sender ID: {r}"))}
        Ok(hex(&id))
    }
    // One lookup shared by USB and multicast, even if multicast is disabled.
    // Caches both success and failure for this service process to avoid races.
    pub fn machine_id()->Result<String,String>{
        static ID:std::sync::OnceLock<Result<String,String>>=std::sync::OnceLock::new();
        ID.get_or_init(read_machine_id).clone()
    }
    fn socket(settings:&Settings)->io::Result<UdpSocket>{
        let socket=UdpSocket::bind((Ipv4Addr::UNSPECIFIED,0))?;
        socket.set_nonblocking(true)?;
        socket.set_multicast_ttl_v4(1)?;
        socket.set_multicast_loop_v4(true)?; // useful for local test receiver
        if let Some(interface)=settings.interface {
            // Winsock IP_MULTICAST_IF = 9, in_addr bytes in network order.
            let octets=interface.octets();
            let r=unsafe{setsockopt(socket.as_raw_socket() as usize,0,9,octets.as_ptr().cast(),4)};
            if r!=0{return Err(io::Error::from_raw_os_error(unsafe{WSAGetLastError()}))}
        }
        Ok(socket)
    }
    pub struct Publisher{
        settings:Settings,dest:SocketAddrV4,id:String,session:String,hostname:String,seq:u32,buf:String,
        socket:Option<UdpSocket>,retry:Instant,last_error:Option<Instant>,pub sent:u64,pub failed:u64,
    }
    impl Publisher{
        pub fn new(settings:&Settings,display_name:Option<&str>)->Result<Self,String>{
            Ok(Self{settings:settings.clone(),dest:SocketAddrV4::new(settings.group,settings.port),id:machine_id()?,
                session:hex(&random::<8>()?),hostname:protocol::resolved_display_name(display_name),seq:0,buf:String::with_capacity(MAX_PACKET),
                socket:None,retry:Instant::now(),last_error:None,sent:0,failed:0})
        }
        pub fn send(&mut self,s:&Snapshot,cables:Option<CableReadings>,utc:Option<u64>)->Option<String>{
            if Instant::now()<self.retry{return None}
            let result=(||->io::Result<()>{
                if self.socket.is_none(){self.socket=Some(socket(&self.settings)?);}
                self.seq=self.seq.wrapping_add(1);
                if !encode(&mut self.buf,&self.id,&self.session,self.seq,utc,&self.hostname,s,cables){return Err(io::Error::new(io::ErrorKind::InvalidData,"multicast packet exceeded bound"))}
                let n=self.socket.as_ref().unwrap().send_to(self.buf.as_bytes(),self.dest)?;
                if n!=self.buf.len(){return Err(io::Error::new(io::ErrorKind::WriteZero,"short UDP send"))}Ok(())
            })();
            match result{
                Ok(())=>{self.sent+=1;None},
                Err(e)=>{self.failed+=1;self.socket=None;self.retry=Instant::now()+Duration::from_secs(5);
                    if self.last_error.is_none_or(|t|t.elapsed()>=Duration::from_secs(30)){self.last_error=Some(Instant::now());Some(format!("Multicast output temporarily unavailable: {e}"))}else{None}}
            }
        }
        pub fn reset_socket(&mut self){self.socket=None;self.retry=Instant::now();}
    }
}
#[cfg(all(windows,target_arch="x86_64"))]
pub use native::{Publisher,machine_id};

#[cfg(test)]mod tests{
    use super::*;
    #[test]fn enabled_by_default(){
        let s=Settings::default();
        assert!(s.enabled);
        assert_eq!(s.group,GROUP);
        assert_eq!(s.port,PORT);
        assert!(s.interface.is_none());
    }
    #[test]fn wire(){
        let mut b=String::new();let s=Snapshot{cpu_temp:Some(52.3),gpu_load:Some(90.0),ram:Some((8.0,16.0)),cpu_name:"A\"B\\C".into(),..Default::default()};
        assert!(encode(&mut b,"0123456789abcdef0123456789abcdef","012345679abcdef0",7,Some(1798502401000),"TEST-PC",&s,Some([CableReading::Fault,CableReading::Temp(412)])));
        assert!(b.contains("\"values\":[523,null,null,900,500,null,null,412],\"faults\":1"));
        assert!(b.contains("\"cpu\":\"ABC\""));
        assert!(!encode(&mut b,"invalid","012345679abcdef0",7,None,"TEST",&s,None));
    }
    #[test]fn bounded_and_config(){
        let mut b=String::new();let s=Snapshot{cpu_name:"x".repeat(10000),gpu_name:"\"".repeat(10000),gpu_temp:Some(f64::INFINITY),..Default::default()};
        assert!(encode(&mut b,"0123456789abcdef0123456789abcdef","012345679abcdef0",u32::MAX,Some(0),&"a".repeat(1000),&s,None));
        assert!(b.len()<MAX_PACKET&&b.contains("\"utc_ms\":null"));
        assert!(parse_group("239.255.77.77").is_ok()&&parse_group("8.8.8.8").is_err());
        assert!(parse_port("47777").is_ok()&&parse_port("1").is_err());
        assert!(parse_interface("192.168.1.200").is_ok()&&parse_interface("239.1.2.3").is_err());
    }
}
