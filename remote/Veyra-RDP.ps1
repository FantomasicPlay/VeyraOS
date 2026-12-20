param(
    [Parameter(Mandatory=$true)]
    [ValidatePattern('^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*$')]
    [string]$Target,
    [switch]$Install
)
$ErrorActionPreference = 'Stop'
if ($Install) {
    $dir = Join-Path $env:LOCALAPPDATA 'Veyra'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $copy = Join-Path $dir 'Veyra-RDP.ps1'
    if ($PSCommandPath -ne $copy) { Copy-Item -LiteralPath $PSCommandPath -Destination $copy }
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Veyra RDP.lnk'))
    $link.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $link.Arguments = '-NoProfile -File "' + $copy + '" -Target ' + $Target
    $link.IconLocation = "$env:SystemRoot\System32\mstsc.exe,0"
    $link.Save()
    return
}

$tunnel = $null
$file = Join-Path $env:TEMP ("Veyra-" + [guid]::NewGuid().ToString('N') + ".rdp")
try {
    $ssh = (Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
    $port = 13389
    if (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) {
        $port = Get-Random -Minimum 49152 -Maximum 65535
    }
    $options = @('-N','-T','-o','ExitOnForwardFailure=yes','-o','ServerAliveInterval=20',
                 '-o','ServerAliveCountMax=3','-o','ConnectTimeout=10',
                 '-L',"127.0.0.1:$($port):127.0.0.1:3389",$Target)
    Write-Host "Connecting to $Target via SSH..."
    $tunnel = Start-Process -FilePath $ssh -ArgumentList $options -NoNewWindow -PassThru
    $until = (Get-Date).AddMinutes(3)
    do {
        if ($tunnel.HasExited) { throw 'SSH stopped. Check the address and credentials.' }
        if ((Get-Date) -gt $until) { throw 'SSH login timed out.' }
        Start-Sleep -Milliseconds 350
        $ready = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -OwningProcess $tunnel.Id -ErrorAction SilentlyContinue
    } until ($ready)
    @(
        "full address:s:127.0.0.1:$port"
        'screen mode id:i:1'
        'smart sizing:i:1'
        'dynamic resolution:i:0'
        'redirectclipboard:i:1'
        'redirectprinters:i:0'
        'drivestoredirect:s:'
    ) | Set-Content -LiteralPath $file -Encoding Unicode
    $client = Start-Process -FilePath "$env:SystemRoot\System32\mstsc.exe" -ArgumentList ('"' + $file + '"') -PassThru
    while (-not $client.WaitForExit(750)) {
        if ($tunnel.HasExited) { throw 'SSH connection lost. Reopen Veyra RDP.' }
    }
} catch {
    Write-Host $_ -ForegroundColor Red
    Read-Host 'Press Enter to close' | Out-Null
    exit 1
} finally {
    if ($tunnel -and -not $tunnel.HasExited) { $tunnel.Kill() }
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
}
