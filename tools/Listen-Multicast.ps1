[CmdletBinding()]
param(
    [string]$Group='239.255.77.77',
    [ValidateRange(1024,65535)][int]$Port=47777,
    [string]$Interface='',
    [ValidateRange(1,3600)][int]$Seconds=30,
    [switch]$Raw
)
$ErrorActionPreference='Stop'
$groupIP=[Net.IPAddress]::Parse($Group)
if($groupIP.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or $groupIP.GetAddressBytes()[0] -ne 239){throw 'Choose a 239/8 IPv4 multicast address.'}
$client=[Net.Sockets.UdpClient]::new([Net.Sockets.AddressFamily]::InterNetwork)
$remote=[Net.IPEndPoint]::new([Net.IPAddress]::Any,0)
$seen=@{}
try {
    $client.ExclusiveAddressUse=$false
    $client.Client.SetSocketOption([Net.Sockets.SocketOptionLevel]::Socket,[Net.Sockets.SocketOptionName]::ReuseAddress,$true)
    $client.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Any,$Port))
    $client.Client.ReceiveTimeout=500
    if($Interface){$client.JoinMulticastGroup($groupIP,[Net.IPAddress]::Parse($Interface))}
    else{$client.JoinMulticastGroup($groupIP)}
    Write-Host "Listening on $Group port $Port for $Seconds seconds (untrusted telemetry only)"
    $until=[Diagnostics.Stopwatch]::StartNew()
    while($until.Elapsed.TotalSeconds -lt $Seconds){
        try{$bytes=$client.Receive([ref]$remote)}
        catch{
            $cause=$_.Exception
            while($cause.InnerException){$cause=$cause.InnerException}
            if($cause -is [Net.Sockets.SocketException] -and $cause.SocketErrorCode -eq [Net.Sockets.SocketError]::TimedOut){continue}
            throw
        }
        if($bytes.Length -gt 768){continue}
        try{$text=[Text.Encoding]::ASCII.GetString($bytes);$p=ConvertFrom-Json -InputObject $text -ErrorAction Stop}catch{continue}
        if($p.v -ne 1 -or $p.id -cnotmatch '^[0-9a-f]{32}$' -or $p.session -cnotmatch '^[0-9a-f]{16}$' -or @($p.values).Count -ne 8 -or $p.name -cnotmatch '^[A-Za-z0-9_-]{1,36}$'){continue}
        if(-not $seen.ContainsKey($p.id)){$seen[$p.id]=[pscustomobject]@{PC=$p.name;ID=$p.id;IP=$remote.Address.ToString();Packets=0;LastSequence=0}}
        $entry=$seen[$p.id];$entry.PC=$p.name;$entry.IP=$remote.Address.ToString();$entry.Packets++;$entry.LastSequence=$p.seq
        if($Raw){Write-Output $text}
        else {
            $values=@(for($i=0;$i -lt 8;$i++){if($null -eq $p.values[$i]){'N/A'}else{'{0:F1}' -f ([double]$p.values[$i]/10)}})
            Write-Host ("{0} {1} seq={2} CPU={3}C/{4}% GPU={5}C/{6}% RAM={7}% VRAM={8}% cable={9}/{10}C faults={11}" -f $p.name,$entry.IP,$p.seq,$values[0],$values[1],$values[2],$values[3],$values[4],$values[5],$values[6],$values[7],$p.faults)
        }
    }
} finally {$client.Dispose()}
if(-not $Raw){$seen.Values | Sort-Object PC | Format-Table PC,IP,Packets,LastSequence,ID -AutoSize}
