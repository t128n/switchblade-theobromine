# Installs the Theobromine helper program for Windows and adds its folder to the user's Path,
# the only place where Switchblade for Windows looks for programs.
& {
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $base = $env:THEOBROMINE_BASE_URL
    if (-not $base) { $base = 'https://github.com/t128n/switchblade-theobromine/releases/latest/download' }
    $asset = 'switchblade-theobromine-windows-x86_64.exe'
    $dir = Join-Path $env:LOCALAPPDATA 'Programs\switchblade-theobromine'
    $program = Join-Path $dir 'switchblade-theobromine.exe'
    New-Item -ItemType Directory -Force $dir | Out-Null

    $web = New-Object Net.WebClient
    $download = "$program.download"
    try {
        $web.DownloadFile("$base/$asset", $download)
        $line = $web.DownloadString("$base/SHA256SUMS") -split "`n" | Where-Object { $_.Trim().EndsWith(" $asset") }
        if (-not $line -or (Get-FileHash $download -Algorithm SHA256).Hash -ne ($line -split ' ')[0]) {
            throw 'The download is damaged. Nothing was installed.'
        }
        # Windows cannot replace a program while it runs. After "off", only its message can still be on the screen.
        if (Test-Path $program) {
            & $program off | Out-Null
            Get-Process switchblade-theobromine -ErrorAction SilentlyContinue | Stop-Process -Force -PassThru | Wait-Process -Timeout 5
        }
        Move-Item -Force $download $program
    } finally {
        Remove-Item -Force -ErrorAction SilentlyContinue $download
    }

    $path = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($path -split ';') -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', (@($path, $dir) | Where-Object { $_ }) -join ';', 'User')
        Write-Output 'Restart Switchblade so that it finds the program.'
    }
    Write-Output "Installed $program"
}
