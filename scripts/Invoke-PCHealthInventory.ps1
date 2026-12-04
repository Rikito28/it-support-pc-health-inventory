<#
.SYNOPSIS
    1-Click PC Health & Asset Inventory Automation Script.

.DESCRIPTION
    Skrip otomasi berbasis PowerShell untuk melakukan pemeliharaan dasar sistem Windows
    (pembersihan berkas sementara secara aman dan pemulihan layanan kritis), mengumpulkan
    data inventaris perangkat keras serta status keamanan Windows Defender, dan mengekspor
    laporan ke format CSV, HTML mandiri, serta log audit terstruktur.

.PARAMETER OpenReport
    Jika diaktifkan, laporan HTML yang dihasilkan akan otomatis dibuka pada browser default
    setelah seluruh tahapan eksekusi selesai.

.EXAMPLE
    .\scripts\Invoke-PCHealthInventory.ps1
    Menjalankan seluruh 5 tahap pemeliharaan, inventarisasi, dan ekspor laporan.

.EXAMPLE
    .\scripts\Invoke-PCHealthInventory.ps1 -OpenReport
    Menjalankan seluruh tahapan dan langsung membuka laporan HTML hasil eksekusi.

.NOTES
    Platform        : Windows 10 / Windows 11 (PowerShell 5.1+)
    Prasyarat       : Hak akses Administrator
    Prinsip Keamanan: Zero User-Data Touch (Documents, Desktop, Downloads, Pictures dilarang diakses)
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false)]
    [switch]$OpenReport
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Variabel global sesi untuk pencatatan log audit terpusat
$script:LogFilePath = $null

#region Fungsi Utilitas & Logging

<#
.SYNOPSIS
    Mencatat aktivitas eksekusi skrip ke konsol dan berkas log audit.
.DESCRIPTION
    Menulis entri log terstruktur dengan format [Timestamp] [Level] [Stage] Message.
    Jika berkas log sudah diinisialisasi pada Tahap 1, entri langsung ditulis ke berkas.
#>
function Write-AuditLog {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [ValidateSet('INFO', 'SUCCESS', 'WARNING', 'ERROR')]
        [string]$Level = 'INFO',

        [Parameter(Mandatory = $false)]
        [string]$Stage = 'INIT'
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $formattedLine = "[{0}] [{1}] [{2}] {3}" -f $timestamp, $Level, $Stage, $Message

    switch ($Level) {
        'INFO'    { Write-Host $formattedLine -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $formattedLine -ForegroundColor Green }
        'WARNING' { Write-Host $formattedLine -ForegroundColor Yellow }
        'ERROR'   { Write-Host $formattedLine -ForegroundColor Red }
    }

    if (-not [string]::IsNullOrWhiteSpace($script:LogFilePath)) {
        try {
            Add-Content -LiteralPath $script:LogFilePath -Value $formattedLine -Encoding UTF8 -ErrorAction Stop
        }
        catch {
            Write-Warning "Gagal menulis ke berkas log ($($script:LogFilePath)): $($_.Exception.Message)"
        }
    }
}

<#
.SYNOPSIS
    Mengonversi teks agar aman dirender di dalam dokumen HTML.
#>
function ConvertTo-SafeHtml {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text
    )

    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

#endregion

#region Tahap 1: Validasi Prasyarat

<#
.SYNOPSIS
    Memvalidasi hak akses Administrator serta menyiapkan struktur folder reports/ dan logs/.
.DESCRIPTION
    Tahap 1 memastikan skrip berjalan dengan hak akses Administrator. Jika tidak,
    peringatan ditampilkan dan eksekusi dihentikan. Direktori reports/ dan logs/
    dibuat otomatis pada root proyek apabila belum tersedia.
#>
function Initialize-Prerequisites {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$Hostname,

        [Parameter(Mandatory = $true)]
        [string]$RunTimestamp
    )

    # 1. Validasi hak akses Administrator
    $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $windowsPrincipal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
    $isAdministrator = $windowsPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdministrator) {
        Write-Host ""
        Write-Host "==================================================================" -ForegroundColor Red
        Write-Host " [PERINGATAN] HAK AKSES ADMINISTRATOR DIPERLUKAN" -ForegroundColor Red
        Write-Host "==================================================================" -ForegroundColor Red
        Write-Warning "Skrip ini harus dijalankan dengan hak akses Administrator untuk membersihkan Windows Temp, me-restart Print Spooler, membersihkan DNS Cache, dan membaca status Windows Defender."
        Write-Host "Langkah perbaikan:" -ForegroundColor Yellow
        Write-Host "  1. Tutup jendela PowerShell ini." -ForegroundColor Yellow
        Write-Host "  2. Klik kanan ikon PowerShell -> pilih 'Run as Administrator'." -ForegroundColor Yellow
        Write-Host "  3. Jalankan ulang: .\scripts\Invoke-PCHealthInventory.ps1" -ForegroundColor Yellow
        Write-Host "==================================================================" -ForegroundColor Red
        Write-Host ""
        return [PSCustomObject]@{
            IsValid = $false
        }
    }

    # 2. Pastikan direktori reports/ dan logs/ tersedia secara otomatis
    $reportsDir = Join-Path -Path $ProjectRoot -ChildPath 'reports'
    $logsDir    = Join-Path -Path $ProjectRoot -ChildPath 'logs'

    foreach ($dirPath in @($reportsDir, $logsDir)) {
        if (-not (Test-Path -LiteralPath $dirPath -PathType Container)) {
            New-Item -ItemType Directory -Path $dirPath -Force | Out-Null
        }
    }

    # 3. Inisialisasi berkas log audit
    $logFileName = "PCHealth_{0}_{1}.log" -f $Hostname, $RunTimestamp
    $script:LogFilePath = Join-Path -Path $logsDir -ChildPath $logFileName

    Write-AuditLog -Stage 'TAHAP-1' -Level 'INFO' -Message "Memulai eksekusi 1-Click PC Health & Asset Inventory pada perangkat '$Hostname'."
    Write-AuditLog -Stage 'TAHAP-1' -Level 'SUCCESS' -Message "Validasi hak akses Administrator berhasil (User: $($currentIdentity.Name))."
    Write-AuditLog -Stage 'TAHAP-1' -Level 'INFO' -Message "Direktori reports siap: $reportsDir"
    Write-AuditLog -Stage 'TAHAP-1' -Level 'INFO' -Message "Direktori logs siap: $logsDir"

    return [PSCustomObject]@{
        IsValid    = $true
        ReportsDir = $reportsDir
        LogsDir    = $logsDir
        LogFile    = $script:LogFilePath
        ExecutedBy = $currentIdentity.Name
    }
}

#endregion

#region Tahap 2: Pembersihan Sistem yang Aman

<#
.SYNOPSIS
    Mengembalikan daftar direktori pribadi pengguna yang dilarang keras disentuh.
.DESCRIPTION
    Mengumpulkan jalur aktual Documents, Desktop, Downloads, dan Pictures milik pengguna
    untuk memastikan skrip tidak pernah membaca, mengakses, atau menghapus isinya.
#>
function Get-ProtectedUserDirectories {
    [CmdletBinding()]
    param ()

    $protectedPaths = New-Object System.Collections.Generic.List[string]

    $candidates = @(
        [Environment]::GetFolderPath('MyDocuments'),
        [Environment]::GetFolderPath('DesktopDirectory'),
        [Environment]::GetFolderPath('MyPictures')
    )

    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        $candidates += @(
            (Join-Path -Path $env:USERPROFILE -ChildPath 'Documents'),
            (Join-Path -Path $env:USERPROFILE -ChildPath 'Desktop'),
            (Join-Path -Path $env:USERPROFILE -ChildPath 'Downloads'),
            (Join-Path -Path $env:USERPROFILE -ChildPath 'Pictures')
        )
    }

    # Cek jalur Downloads dari Windows User Shell Folders apabila dipindahkan (redirected)
    try {
        $shellFoldersKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
        if (Test-Path -LiteralPath $shellFoldersKey) {
            $regProps = Get-ItemProperty -LiteralPath $shellFoldersKey -ErrorAction SilentlyContinue
            if ($null -ne $regProps -and $regProps.PSObject.Properties['{374DE290-123F-4565-9164-39C4925E467B}']) {
                $downloadsExpanded = [Environment]::ExpandEnvironmentVariables($regProps.'{374DE290-123F-4565-9164-39C4925E467B}')
                $candidates += $downloadsExpanded
            }
        }
    }
    catch {
        # Abaikan jika pembacaan registri tidak tersedia; fallback USERPROFILE\Downloads tetap aktif
    }

    foreach ($path in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($path)) {
            try {
                $normalized = [System.IO.Path]::GetFullPath($path).TrimEnd('\')
                if (-not $protectedPaths.Contains($normalized)) {
                    $protectedPaths.Add($normalized)
                }
            }
            catch {
                continue
            }
        }
    }

    return $protectedPaths
}

<#
.SYNOPSIS
    Memvalidasi bahwa jalur target benar-benar berada di dalam direktori Temp yang diizinkan
    dan bukan bagian dari direktori pribadi pengguna yang dilindungi.
#>
function Test-SafeTempTarget {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$CandidatePath,

        [Parameter(Mandatory = $true)]
        [string[]]$AllowedRoots,

        [Parameter(Mandatory = $true)]
        [string[]]$ProtectedPaths
    )

    try {
        $fullCandidate = [System.IO.Path]::GetFullPath($CandidatePath).TrimEnd('\')
    }
    catch {
        return $false
    }

    # Larang keras akses ke Documents, Desktop, Downloads, dan Pictures
    foreach ($protected in $ProtectedPaths) {
        if ($fullCandidate.Equals($protected, [System.StringComparison]::OrdinalIgnoreCase) -or
            $fullCandidate.StartsWith("$protected\", [System.StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }

    # Pastikan jalur berada tepat di dalam salah satu root Temp yang diizinkan
    foreach ($root in $AllowedRoots) {
        $normRoot = $root.TrimEnd('\')
        if ($fullCandidate.Equals($normRoot, [System.StringComparison]::OrdinalIgnoreCase) -or
            $fullCandidate.StartsWith("$normRoot\", [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    return $false
}

<#
.SYNOPSIS
    Membersihkan berkas sementara pada Windows Temp dan User Temp secara aman.
.DESCRIPTION
    Tahap 2 hanya menargetkan Windows Temp dan User Temp. Berkas yang sedang dikunci oleh
    sistem dilewati dengan aman menggunakan blok try/catch. Folder pribadi pengguna
    (Documents, Desktop, Downloads, Pictures) diblokir secara eksplisit.
#>
function Invoke-SafeSystemCleanup {
    [CmdletBinding()]
    param ()

    Write-AuditLog -Stage 'TAHAP-2' -Level 'INFO' -Message "Memulai pembersihan berkas sementara sistem (Zero User-Data Touch)."

    $protectedPaths = @(Get-ProtectedUserDirectories)

    $windowsTempPath = if (-not [string]::IsNullOrWhiteSpace($env:SystemRoot)) {
        [System.IO.Path]::GetFullPath((Join-Path -Path $env:SystemRoot -ChildPath 'Temp')).TrimEnd('\')
    } else { $null }
    $userTempPath = if (-not [string]::IsNullOrWhiteSpace($env:TEMP)) {
        [System.IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')
    } else { $null }

    $targetLocations = @(
        $(if ($windowsTempPath) { [PSCustomObject]@{ Label = 'Windows Temp'; Path = $windowsTempPath } }),
        $(if ($userTempPath)    { [PSCustomObject]@{ Label = 'User Temp';    Path = $userTempPath } })
    ) | Where-Object { $null -ne $_ }

    # Deduplikasi apabila Windows Temp dan User Temp kebetulan menunjuk ke jalur identik
    $uniqueTargets = New-Object System.Collections.Generic.List[object]
    $seenPaths = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($loc in $targetLocations) {
        if ($seenPaths.Add($loc.Path)) {
            $uniqueTargets.Add($loc)
        }
    }

    $allowedRoots = @($uniqueTargets | ForEach-Object { $_.Path })

    $totalDeletedFiles = 0
    $totalSkippedFiles = 0
    $totalDeletedDirs  = 0
    $totalFreedBytes   = [int64]0
    $locationSummaries = New-Object System.Collections.Generic.List[object]

    foreach ($target in $uniqueTargets) {
        $locDeletedFiles = 0
        $locSkippedFiles = 0
        $locFreedBytes   = [int64]0

        if (-not (Test-SafeTempTarget -CandidatePath $target.Path -AllowedRoots $allowedRoots -ProtectedPaths $protectedPaths)) {
            Write-AuditLog -Stage 'TAHAP-2' -Level 'ERROR' -Message "Jalur ditolak oleh pengaman Zero User-Data Touch: $($target.Path)"
            continue
        }

        if (-not (Test-Path -LiteralPath $target.Path -PathType Container)) {
            Write-AuditLog -Stage 'TAHAP-2' -Level 'WARNING' -Message "Direktori target tidak ditemukan: $($target.Path)"
            $locationSummaries.Add([PSCustomObject]@{
                Location     = $target.Label
                Path         = $target.Path
                DeletedFiles = 0
                SkippedFiles = 0
                FreedMB      = 0.0
                Status       = 'Tidak Ditemukan'
            })
            continue
        }

        Write-AuditLog -Stage 'TAHAP-2' -Level 'INFO' -Message "Memindai $($target.Label): $($target.Path)"

        # Tahap 2a: Hapus berkas sementara (melewati symlink/junction dan berkas terkunci)
        try {
            $files = Get-ChildItem -LiteralPath $target.Path -File -Recurse -Force -ErrorAction SilentlyContinue
            foreach ($file in $files) {
                # Lewati reparse point (symlink/junction) demi keamanan
                if (($file.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    $locSkippedFiles++
                    continue
                }

                if (-not (Test-SafeTempTarget -CandidatePath $file.FullName -AllowedRoots $allowedRoots -ProtectedPaths $protectedPaths)) {
                    $locSkippedFiles++
                    continue
                }

                $fileSize = [int64]$file.Length
                try {
                    Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                    $locDeletedFiles++
                    $locFreedBytes += $fileSize
                }
                catch {
                    # Berkas sedang dipakai sistem atau akses ditolak -> lewati secara aman
                    $locSkippedFiles++
                }
            }
        }
        catch {
            Write-AuditLog -Stage 'TAHAP-2' -Level 'WARNING' -Message "Sebagian berkas pada $($target.Label) tidak dapat dienumerasi: $($_.Exception.Message)"
        }

        # Tahap 2b: Bersihkan subdirektori kosong di dalam Temp (dari terdalam ke terluar)
        try {
            $subDirs = Get-ChildItem -LiteralPath $target.Path -Directory -Recurse -Force -ErrorAction SilentlyContinue |
                Sort-Object -Property @{ Expression = { $_.FullName.Length } } -Descending

            foreach ($subDir in $subDirs) {
                if (($subDir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    continue
                }

                if (-not (Test-SafeTempTarget -CandidatePath $subDir.FullName -AllowedRoots $allowedRoots -ProtectedPaths $protectedPaths)) {
                    continue
                }

                try {
                    $remaining = @(Get-ChildItem -LiteralPath $subDir.FullName -Force -ErrorAction SilentlyContinue)
                    if ($remaining.Count -eq 0) {
                        Remove-Item -LiteralPath $subDir.FullName -Force -ErrorAction Stop
                        $totalDeletedDirs++
                    }
                }
                catch {
                    # Folder masih dipakai oleh proses aktif -> lewati secara aman
                }
            }
        }
        catch {
            # Abaikan kegagalan enumerasi subdirektori
        }

        $locFreedMB = [math]::Round($locFreedBytes / 1MB, 2)
        $totalDeletedFiles += $locDeletedFiles
        $totalSkippedFiles += $locSkippedFiles
        $totalFreedBytes   += $locFreedBytes

        Write-AuditLog -Stage 'TAHAP-2' -Level 'SUCCESS' -Message "$($target.Label) selesai: $locDeletedFiles berkas dihapus, $locSkippedFiles dilewati (sedang dipakai), $locFreedMB MB dibebaskan."

        $locationSummaries.Add([PSCustomObject]@{
            Location     = $target.Label
            Path         = $target.Path
            DeletedFiles = $locDeletedFiles
            SkippedFiles = $locSkippedFiles
            FreedMB      = $locFreedMB
            Status       = 'Selesai'
        })
    }

    $totalFreedMB = [math]::Round($totalFreedBytes / 1MB, 2)
    Write-AuditLog -Stage 'TAHAP-2' -Level 'SUCCESS' -Message "Total kapasitas penyimpanan dibebaskan: $totalFreedMB MB ($totalDeletedFiles berkas dihapus, $totalDeletedDirs folder kosong dihapus, $totalSkippedFiles berkas terkunci dilewati)."

    return [PSCustomObject]@{
        DeletedFiles      = $totalDeletedFiles
        SkippedFiles      = $totalSkippedFiles
        DeletedEmptyDirs  = $totalDeletedDirs
        FreedBytes        = $totalFreedBytes
        FreedMB           = $totalFreedMB
        ProtectedFolders  = 'Documents, Desktop, Downloads, Pictures (Tidak Tersentuh)'
        LocationBreakdown = $locationSummaries.ToArray()
    }
}

#endregion

#region Tahap 3: Pemulihan Layanan Kritis

<#
.SYNOPSIS
    Memuat ulang layanan Print Spooler dan membersihkan tembolok DNS sistem.
.DESCRIPTION
    Tahap 3 mencatat status sebelum dan sesudah pemulihan untuk layanan Print Spooler
    (Spooler) serta DNS Client Cache (Clear-DnsClientCache & status layanan Dnscache).
#>
function Invoke-CriticalServiceRecovery {
    [CmdletBinding()]
    param ()

    Write-AuditLog -Stage 'TAHAP-3' -Level 'INFO' -Message "Memulai pemulihan layanan kritis (Print Spooler & DNS Cache)."

    # 1. Pemulihan Print Spooler
    $spoolerBefore = 'Tidak Ditemukan'
    $spoolerAfter  = 'Tidak Ditemukan'
    $spoolerAction = 'Muat Ulang Layanan (Restart-Service)'
    $spoolerResult = 'Gagal'

    try {
        $spoolerSvc = Get-Service -Name 'Spooler' -ErrorAction Stop
        $spoolerBefore = $spoolerSvc.Status.ToString()
        Write-AuditLog -Stage 'TAHAP-3' -Level 'INFO' -Message "Status Print Spooler sebelum pemulihan: $spoolerBefore (StartType: $($spoolerSvc.StartType))."

        if ($spoolerSvc.StartType -eq 'Disabled') {
            $spoolerAfter = $spoolerBefore
            $spoolerResult = 'Dilewati (Disabled)'
            Write-AuditLog -Stage 'TAHAP-3' -Level 'WARNING' -Message "Layanan Print Spooler dalam status Disabled sehingga tidak dipaksa aktif."
        }
        else {
            if ($spoolerSvc.Status -eq 'Running') {
                Restart-Service -Name 'Spooler' -Force -ErrorAction Stop
            }
            else {
                Start-Service -Name 'Spooler' -ErrorAction Stop
            }

            $spoolerSvc.Refresh()
            try {
                $spoolerSvc.WaitForStatus('Running', [TimeSpan]::FromSeconds(10))
            }
            catch {
                # Status akan dibaca ulang di bawah
            }

            $spoolerSvcAfter = Get-Service -Name 'Spooler' -ErrorAction Stop
            $spoolerAfter = $spoolerSvcAfter.Status.ToString()

            if ($spoolerAfter -eq 'Running') {
                $spoolerResult = 'Berhasil'
                Write-AuditLog -Stage 'TAHAP-3' -Level 'SUCCESS' -Message "Print Spooler berhasil dipulihkan (Sebelum: $spoolerBefore -> Sesudah: $spoolerAfter)."
            }
            else {
                $spoolerResult = 'Perlu Perhatian'
                Write-AuditLog -Stage 'TAHAP-3' -Level 'WARNING' -Message "Status Print Spooler setelah pemulihan: $spoolerAfter (Sebelum: $spoolerBefore)."
            }
        }
    }
    catch {
        $spoolerResult = 'Gagal'
        Write-AuditLog -Stage 'TAHAP-3' -Level 'ERROR' -Message "Gagal memulihkan Print Spooler: $($_.Exception.Message)"
    }

    # 2. Pembersihan Tembolok DNS (DNS Cache Flush)
    $dnsServiceStatusBefore = 'Tidak Diketahui'
    $dnsServiceStatusAfter  = 'Tidak Diketahui'
    $dnsEntriesBefore       = 'N/A'
    $dnsEntriesAfter        = 'N/A'
    $dnsBeforeSummary       = 'N/A'
    $dnsAfterSummary        = 'N/A'
    $dnsResult              = 'Gagal'

    try {
        $dnsSvc = Get-Service -Name 'Dnscache' -ErrorAction SilentlyContinue
        if ($null -ne $dnsSvc) {
            $dnsServiceStatusBefore = $dnsSvc.Status.ToString()
        }

        if (Get-Command -Name 'Get-DnsClientCache' -ErrorAction SilentlyContinue) {
            try {
                $cacheBefore = @(Get-DnsClientCache -ErrorAction Stop)
                $dnsEntriesBefore = "$($cacheBefore.Count) entri"
            }
            catch {
                $dnsEntriesBefore = 'Tidak terbaca'
            }
        }

        $dnsBeforeSummary = "Dnscache: $dnsServiceStatusBefore | Cache: $dnsEntriesBefore"
        Write-AuditLog -Stage 'TAHAP-3' -Level 'INFO' -Message "Status DNS sebelum flush -> $dnsBeforeSummary"

        if (Get-Command -Name 'Clear-DnsClientCache' -ErrorAction SilentlyContinue) {
            Clear-DnsClientCache -ErrorAction Stop
        }
        else {
            $null = & ipconfig.exe /flushdns
            if ($LASTEXITCODE -ne 0) {
                throw "ipconfig /flushdns keluar dengan kode $LASTEXITCODE"
            }
        }

        $dnsSvcAfter = Get-Service -Name 'Dnscache' -ErrorAction SilentlyContinue
        if ($null -ne $dnsSvcAfter) {
            $dnsServiceStatusAfter = $dnsSvcAfter.Status.ToString()
        }

        if (Get-Command -Name 'Get-DnsClientCache' -ErrorAction SilentlyContinue) {
            try {
                $cacheAfter = @(Get-DnsClientCache -ErrorAction Stop)
                $dnsEntriesAfter = "$($cacheAfter.Count) entri"
            }
            catch {
                $dnsEntriesAfter = 'Dibersihkan'
            }
        }
        else {
            $dnsEntriesAfter = 'Dibersihkan'
        }

        $dnsAfterSummary = "Dnscache: $dnsServiceStatusAfter | Cache: $dnsEntriesAfter"
        $dnsResult = 'Berhasil'
        Write-AuditLog -Stage 'TAHAP-3' -Level 'SUCCESS' -Message "Tembolok DNS berhasil dibersihkan -> $dnsAfterSummary"
    }
    catch {
        $dnsAfterSummary = "Dnscache: $dnsServiceStatusAfter | Error"
        $dnsResult = 'Gagal'
        Write-AuditLog -Stage 'TAHAP-3' -Level 'ERROR' -Message "Gagal membersihkan tembolok DNS: $($_.Exception.Message)"
    }

    return [PSCustomObject]@{
        PrintSpooler = [PSCustomObject]@{
            ServiceName  = 'Print Spooler (Spooler)'
            StatusBefore = $spoolerBefore
            Action       = $spoolerAction
            StatusAfter  = $spoolerAfter
            Result       = $spoolerResult
        }
        DnsCache = [PSCustomObject]@{
            ServiceName  = 'DNS Client Cache (Dnscache)'
            StatusBefore = $dnsBeforeSummary
            Action       = 'Bersihkan Tembolok DNS (Clear-DnsClientCache)'
            StatusAfter  = $dnsAfterSummary
            Result       = $dnsResult
        }
    }
}

#endregion

#region Tahap 4: Pengumpulan Data Inventaris Aset

<#
.SYNOPSIS
    Mengumpulkan data inventaris perangkat keras, jaringan, sistem operasi, dan keamanan.
.DESCRIPTION
    Tahap 4 mengambil Hostname, Serial Number, Model, Versi OS & Build, Total & Sisa RAM (GB),
    Total & Sisa Penyimpanan Drive C (GB & %), Alamat IPv4 & MAC aktif, Durasi Waktu Nyala
    Perangkat (Uptime), serta Status Perlindungan Real-Time Windows Defender.
#>
function Get-AssetInventoryData {
    [CmdletBinding()]
    param ()

    Write-AuditLog -Stage 'TAHAP-4' -Level 'INFO' -Message "Mengumpulkan data inventaris aset perangkat keras, jaringan, dan keamanan."

    $hostname = $env:COMPUTERNAME

    # Informasi Sistem Komputer & BIOS (Serial Number)
    $manufacturer = 'Tidak Diketahui'
    $model        = 'Tidak Diketahui'
    $serialNumber = 'Tidak Diketahui'

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if (-not [string]::IsNullOrWhiteSpace($cs.Manufacturer)) { $manufacturer = $cs.Manufacturer.Trim() }
        if (-not [string]::IsNullOrWhiteSpace($cs.Model))        { $model        = $cs.Model.Trim() }
    }
    catch {
        Write-AuditLog -Stage 'TAHAP-4' -Level 'WARNING' -Message "Gagal membaca Win32_ComputerSystem: $($_.Exception.Message)"
    }

    try {
        $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop
        if (-not [string]::IsNullOrWhiteSpace($bios.SerialNumber)) { $serialNumber = $bios.SerialNumber.Trim() }
    }
    catch {
        Write-AuditLog -Stage 'TAHAP-4' -Level 'WARNING' -Message "Gagal membaca Serial Number BIOS: $($_.Exception.Message)"
    }

    # Informasi Sistem Operasi, RAM, dan Waktu Nyala (Uptime)
    $osCaption    = 'Windows'
    $osVersion    = 'Tidak Diketahui'
    $osBuild      = 'Tidak Diketahui'
    $osArch       = 'Tidak Diketahui'
    $osDisplayVer = ''

    $totalRamGB   = 0.0
    $freeRamGB    = 0.0
    $usedRamGB    = 0.0
    $ramFreePct   = 0.0
    $ramUsedPct   = 0.0

    $lastBootStr  = 'Tidak Diketahui'
    $uptimeText   = 'Tidak Diketahui'
    $uptimeDays   = 0.0

    try {
        $ntCurrent = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        if ($null -ne $ntCurrent -and $ntCurrent.PSObject.Properties['DisplayVersion'] -and -not [string]::IsNullOrWhiteSpace($ntCurrent.DisplayVersion)) {
            $osDisplayVer = $ntCurrent.DisplayVersion.Trim()
        }
    }
    catch {
        # DisplayVersion opsional
    }

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $osCaption = $os.Caption.Trim()
        $osVersion = $os.Version.Trim()
        $osBuild   = $os.BuildNumber.Trim()
        $osArch    = $os.OSArchitecture.Trim()

        # Kapasitas RAM dalam GB (Win32_OperatingSystem mengembalikan satuan KB)
        $totalRamBytes = [double]$os.TotalVisibleMemorySize * 1KB
        $freeRamBytes  = [double]$os.FreePhysicalMemory * 1KB
        if ($totalRamBytes -gt 0) {
            $totalRamGB = [math]::Round($totalRamBytes / 1GB, 2)
            $freeRamGB  = [math]::Round($freeRamBytes / 1GB, 2)
            $usedRamGB  = [math]::Round(($totalRamBytes - $freeRamBytes) / 1GB, 2)
            $ramFreePct = [math]::Round(($freeRamBytes / $totalRamBytes) * 100, 1)
            $ramUsedPct = [math]::Round(100 - $ramFreePct, 1)
        }

        # Durasi Waktu Nyala Perangkat (Uptime)
        $lastBoot = [datetime]$os.LastBootUpTime
        $lastBootStr = $lastBoot.ToString('yyyy-MM-dd HH:mm:ss')
        $uptimeSpan = (Get-Date) - $lastBoot
        if ($uptimeSpan.TotalSeconds -lt 0) { $uptimeSpan = [TimeSpan]::Zero }

        $uptimeDays = [math]::Round($uptimeSpan.TotalDays, 2)
        $uptimeText = "{0} hari {1} jam {2} menit" -f $uptimeSpan.Days, $uptimeSpan.Hours, $uptimeSpan.Minutes
    }
    catch {
        Write-AuditLog -Stage 'TAHAP-4' -Level 'ERROR' -Message "Gagal membaca data OS/RAM/Uptime: $($_.Exception.Message)"
    }

    $osFullDisplay = if ([string]::IsNullOrWhiteSpace($osDisplayVer)) {
        "$osCaption ($osArch, Build $osBuild)"
    } else {
        "$osCaption $osDisplayVer ($osArch, Build $osBuild)"
    }

    # Kapasitas Penyimpanan Drive C dalam GB dan Persentase
    $driveCTotalGB  = 0.0
    $driveCFreeGB   = 0.0
    $driveCUsedGB   = 0.0
    $driveCFreePct  = 0.0
    $driveCUsedPct  = 0.0

    try {
        $diskC = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
        if ($null -ne $diskC -and $diskC.Size -gt 0) {
            $driveCTotalGB = [math]::Round($diskC.Size / 1GB, 2)
            $driveCFreeGB  = [math]::Round($diskC.FreeSpace / 1GB, 2)
            $driveCUsedGB  = [math]::Round(($diskC.Size - $diskC.FreeSpace) / 1GB, 2)
            $driveCFreePct = [math]::Round(($diskC.FreeSpace / $diskC.Size) * 100, 1)
            $driveCUsedPct = [math]::Round(100 - $driveCFreePct, 1)
        }
    }
    catch {
        Write-AuditLog -Stage 'TAHAP-4' -Level 'ERROR' -Message "Gagal membaca kapasitas Drive C: $($_.Exception.Message)"
    }

    # Alamat IPv4 & MAC Address Aktif
    $activeIPv4       = 'Tidak Terhubung'
    $activeMac        = 'Tidak Diketahui'
    $activeNicName    = 'Tidak Diketahui'

    try {
        if (Get-Command -Name 'Get-NetIPConfiguration' -ErrorAction SilentlyContinue) {
            $netConfigs = @(Get-NetIPConfiguration -ErrorAction Stop | Where-Object {
                $null -ne $_.NetAdapter -and
                $_.NetAdapter.Status -eq 'Up' -and
                $null -ne $_.IPv4Address
            })

            # Prioritaskan adapter yang memiliki Default Gateway aktif
            $primaryConfig = $netConfigs | Where-Object {
                $null -ne $_.PSObject.Properties['IPv4DefaultGateway'] -and
                $null -ne $_.IPv4DefaultGateway -and
                @($_.IPv4Address | ForEach-Object { $_.IPAddress } | Where-Object { $_ -notlike '127.*' -and $_ -notlike '169.254.*' }).Count -gt 0
            } | Select-Object -First 1

            if ($null -eq $primaryConfig) {
                $primaryConfig = $netConfigs | Where-Object {
                    @($_.IPv4Address | ForEach-Object { $_.IPAddress } | Where-Object { $_ -notlike '127.*' -and $_ -notlike '169.254.*' }).Count -gt 0
                } | Select-Object -First 1
            }

            if ($null -ne $primaryConfig) {
                $validIp = @($primaryConfig.IPv4Address | ForEach-Object { $_.IPAddress } |
                    Where-Object { $_ -notlike '127.*' -and $_ -notlike '169.254.*' }) |
                    Select-Object -First 1
                if ($validIp) { $activeIPv4 = $validIp }
                if (-not [string]::IsNullOrWhiteSpace($primaryConfig.NetAdapter.MacAddress)) {
                    $activeMac = $primaryConfig.NetAdapter.MacAddress
                }
                if (-not [string]::IsNullOrWhiteSpace($primaryConfig.InterfaceAlias)) {
                    $activeNicName = $primaryConfig.InterfaceAlias
                }
            }
        }
        else {
            throw "Get-NetIPConfiguration tidak tersedia."
        }
    }
    catch {
        # Fallback ke WMI / .NET NetworkInterface apabila NetTCPIP CIM tidak tersedia
        try {
            $wmiNics = @(Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter "IPEnabled = True" -ErrorAction Stop)
            foreach ($nic in $wmiNics) {
                $ip = @($nic.IPAddress | Where-Object { $_ -match '^\d{1,3}(\.\d{1,3}){3}$' -and $_ -notlike '127.*' -and $_ -notlike '169.254.*' }) | Select-Object -First 1
                if ($ip) {
                    $activeIPv4 = $ip
                    $activeMac = if ($nic.MACAddress) { $nic.MACAddress } else { 'Tidak Diketahui' }
                    $activeNicName = if ($nic.Description) { $nic.Description } else { 'Network Adapter' }
                    break
                }
            }
        }
        catch {
            try {
                $dotNetNics = [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
                    Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -ne 'Loopback' }
                foreach ($nic in $dotNetNics) {
                    $ipProps = $nic.GetIPProperties()
                    $ipv4Obj = $ipProps.UnicastAddresses | Where-Object {
                        $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and
                        $_.Address.ToString() -notlike '127.*' -and
                        $_.Address.ToString() -notlike '169.254.*'
                    } | Select-Object -First 1
                    if ($null -ne $ipv4Obj) {
                        $activeIPv4 = $ipv4Obj.Address.ToString()
                        $macRaw = $nic.GetPhysicalAddress().ToString()
                        if ($macRaw.Length -eq 12) {
                            $activeMac = ($macRaw -replace '(.{2})(?=.)', '$1-')
                        }
                        $activeNicName = $nic.Name
                        break
                    }
                }
            }
            catch {
                Write-AuditLog -Stage 'TAHAP-4' -Level 'WARNING' -Message "Gagal mendeteksi konfigurasi IPv4 aktif: $($_.Exception.Message)"
            }
        }
    }

    # Status Perlindungan Real-Time Windows Defender
    $defenderRealtimeEnabled = $false
    $defenderRealtimeText    = 'Tidak Diketahui'
    $defenderAvEnabled       = 'Tidak Diketahui'
    $defenderServiceStatus   = 'Tidak Diketahui'
    $defenderSigUpdated      = 'Tidak Diketahui'

    try {
        $winDefSvc = Get-Service -Name 'WinDefend' -ErrorAction SilentlyContinue
        if ($null -ne $winDefSvc) {
            $defenderServiceStatus = $winDefSvc.Status.ToString()
        }

        if (Get-Command -Name 'Get-MpComputerStatus' -ErrorAction SilentlyContinue) {
            $mpStatus = Get-MpComputerStatus -ErrorAction Stop
            $defenderRealtimeEnabled = [bool]$mpStatus.RealTimeProtectionEnabled
            $defenderRealtimeText    = if ($defenderRealtimeEnabled) { 'Aktif' } else { 'Nonaktif' }
            $defenderAvEnabled       = if ($mpStatus.AntivirusEnabled) { 'Aktif' } else { 'Nonaktif' }
            if ($null -ne $mpStatus.AntivirusSignatureLastUpdated) {
                $defenderSigUpdated = ([datetime]$mpStatus.AntivirusSignatureLastUpdated).ToString('yyyy-MM-dd HH:mm')
            }
        }
        else {
            $defenderRealtimeText = if ($defenderServiceStatus -eq 'Running') { 'Aktif (Layanan Berjalan)' } else { 'Tidak Tersedia' }
            $defenderRealtimeEnabled = ($defenderServiceStatus -eq 'Running')
        }
    }
    catch {
        Write-AuditLog -Stage 'TAHAP-4' -Level 'WARNING' -Message "Status Windows Defender tidak terbaca penuh: $($_.Exception.Message)"
        if ($defenderServiceStatus -eq 'Running') {
            $defenderRealtimeEnabled = $true
            $defenderRealtimeText    = 'Aktif (Layanan Berjalan)'
        }
        else {
            $defenderRealtimeText = 'Nonaktif / Tidak Terbaca'
        }
    }

    Write-AuditLog -Stage 'TAHAP-4' -Level 'SUCCESS' -Message "Inventaris selesai -> Host: $hostname | OS: $osFullDisplay | RAM Bebas: $freeRamGB/$totalRamGB GB | Drive C Bebas: $driveCFreeGB/$driveCTotalGB GB ($driveCFreePct%) | IPv4: $activeIPv4 | Defender RT: $defenderRealtimeText."

    return [PSCustomObject]@{
        Hostname                   = $hostname
        Manufacturer               = $manufacturer
        Model                      = $model
        SerialNumber               = $serialNumber
        OSCaption                  = $osCaption
        OSDisplayVersion           = $osDisplayVer
        OSVersion                  = $osVersion
        OSBuild                    = $osBuild
        OSArchitecture             = $osArch
        OSFullDisplay              = $osFullDisplay
        TotalRAM_GB                = $totalRamGB
        FreeRAM_GB                 = $freeRamGB
        UsedRAM_GB                 = $usedRamGB
        RAMFreePercent             = $ramFreePct
        RAMUsedPercent             = $ramUsedPct
        DriveC_TotalGB             = $driveCTotalGB
        DriveC_FreeGB              = $driveCFreeGB
        DriveC_UsedGB              = $driveCUsedGB
        DriveC_FreePercent         = $driveCFreePct
        DriveC_UsedPercent         = $driveCUsedPct
        IPv4Address                = $activeIPv4
        MACAddress                 = $activeMac
        NetworkAdapter             = $activeNicName
        LastBootTime               = $lastBootStr
        SystemUptime               = $uptimeText
        SystemUptimeDays           = $uptimeDays
        DefenderRealTimeEnabled    = $defenderRealtimeEnabled
        DefenderRealTimeStatus     = $defenderRealtimeText
        DefenderAntivirusStatus    = $defenderAvEnabled
        DefenderServiceStatus      = $defenderServiceStatus
        DefenderSignatureUpdated   = $defenderSigUpdated
    }
}

#endregion

#region Evaluasi Kesehatan Sistem

<#
.SYNOPSIS
    Mengevaluasi tingkat kesehatan perangkat berdasarkan ambang batas operasional IT.
.DESCRIPTION
    Menentukan status berwarna (Healthy/Hijau, Warning/Kuning, Critical/Merah) untuk
    kapasitas Drive C, memori RAM, durasi uptime, Windows Defender, serta layanan kritis.
#>
function Get-SystemHealthAssessment {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [psobject]$Inventory,

        [Parameter(Mandatory = $true)]
        [psobject]$ServiceRecovery
    )

    # 1. Evaluasi Drive C
    $diskLevel = if ($Inventory.DriveC_FreePercent -lt 10) { 'critical' }
                 elseif ($Inventory.DriveC_FreePercent -lt 20) { 'warning' }
                 else { 'healthy' }
    $diskLabel = switch ($diskLevel) {
        'critical' { 'Kritis' }
        'warning'  { 'Perlu Perhatian' }
        default    { 'Sehat' }
    }

    # 2. Evaluasi RAM
    $ramLevel = if ($Inventory.RAMFreePercent -lt 10) { 'critical' }
                elseif ($Inventory.RAMFreePercent -lt 20) { 'warning' }
                else { 'healthy' }
    $ramLabel = switch ($ramLevel) {
        'critical' { 'Memori Tinggi' }
        'warning'  { 'Moderat' }
        default    { 'Optimal' }
    }

    # 3. Evaluasi Uptime
    $uptimeLevel = if ($Inventory.SystemUptimeDays -gt 14) { 'critical' }
                   elseif ($Inventory.SystemUptimeDays -ge 7) { 'warning' }
                   else { 'healthy' }
    $uptimeLabel = switch ($uptimeLevel) {
        'critical' { 'Perlu Restart' }
        'warning'  { 'Perlu Restart' }
        default    { 'Optimal' }
    }

    # 4. Evaluasi Windows Defender Real-Time Protection
    $defenderLevel = if ($Inventory.DefenderRealTimeEnabled) { 'healthy' } else { 'critical' }
    $defenderLabel = if ($Inventory.DefenderRealTimeEnabled) { 'Terlindungi' } else { 'Rentan (Nonaktif)' }

    # 5. Evaluasi Layanan Kritis
    $spoolerOk = $ServiceRecovery.PrintSpooler.Result -eq 'Berhasil'
    $dnsOk     = $ServiceRecovery.DnsCache.Result -eq 'Berhasil'
    $serviceLevel = if ($spoolerOk -and $dnsOk) { 'healthy' }
                    elseif ($dnsOk -or $spoolerOk) { 'warning' }
                    else { 'critical' }
    $serviceLabel = if ($spoolerOk -and $dnsOk) { 'Semua Pulih' }
                    elseif ($dnsOk -or $spoolerOk) { 'Pulih Sebagian' }
                    else { 'Gagal Dipulihkan' }

    # Status Keseluruhan
    $allLevels = @($diskLevel, $ramLevel, $uptimeLevel, $defenderLevel, $serviceLevel)
    $overallLevel = if ($allLevels -contains 'critical') { 'critical' }
                    elseif ($allLevels -contains 'warning') { 'warning' }
                    else { 'healthy' }

    $overallLabel = switch ($overallLevel) {
        'critical' { 'KRITIS - TINDAKAN SEGERA DIPERLUKAN' }
        'warning'  { 'PERLU PERHATIAN' }
        default    { 'SEHAT & PATUH STANDAR' }
    }

    return [PSCustomObject]@{
        OverallLevel  = $overallLevel
        OverallLabel  = $overallLabel
        DiskLevel     = $diskLevel
        DiskLabel     = $diskLabel
        RamLevel      = $ramLevel
        RamLabel      = $ramLabel
        UptimeLevel   = $uptimeLevel
        UptimeLabel   = $uptimeLabel
        DefenderLevel = $defenderLevel
        DefenderLabel = $defenderLabel
        ServiceLevel  = $serviceLevel
        ServiceLabel  = $serviceLabel
    }
}

#endregion

#region Tahap 5: Ekspor Laporan CSV & HTML Mandiri

<#
.SYNOPSIS
    Mengekspor data inventaris aset dan hasil pemeliharaan ke berkas CSV.
#>
function Export-InventoryCsv {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ReportsDir,

        [Parameter(Mandatory = $true)]
        [string]$RunTimestamp,

        [Parameter(Mandatory = $true)]
        [psobject]$Inventory,

        [Parameter(Mandatory = $true)]
        [psobject]$CleanupResult,

        [Parameter(Mandatory = $true)]
        [psobject]$ServiceRecovery,

        [Parameter(Mandatory = $true)]
        [psobject]$Health
    )

    $csvFileName = "Inventory_{0}_{1}.csv" -f $Inventory.Hostname, $RunTimestamp
    $csvPath     = Join-Path -Path $ReportsDir -ChildPath $csvFileName

    $csvRecord = [PSCustomObject]@{
        ExecutionTimestamp        = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        Hostname                  = $Inventory.Hostname
        Manufacturer              = $Inventory.Manufacturer
        Model                     = $Inventory.Model
        SerialNumber              = $Inventory.SerialNumber
        OSVersion                 = $Inventory.OSFullDisplay
        OSBuild                   = $Inventory.OSBuild
        TotalRAM_GB               = $Inventory.TotalRAM_GB
        FreeRAM_GB                = $Inventory.FreeRAM_GB
        RAMFree_Percent           = $Inventory.RAMFreePercent
        DriveC_Total_GB           = $Inventory.DriveC_TotalGB
        DriveC_Free_GB            = $Inventory.DriveC_FreeGB
        DriveC_Free_Percent       = $Inventory.DriveC_FreePercent
        IPv4Address               = $Inventory.IPv4Address
        MACAddress                = $Inventory.MACAddress
        SystemUptime              = $Inventory.SystemUptime
        SystemUptime_Days         = $Inventory.SystemUptimeDays
        DefenderRealTimeStatus    = $Inventory.DefenderRealTimeStatus
        DefenderSignatureUpdated  = $Inventory.DefenderSignatureUpdated
        TempCleanup_Freed_MB      = $CleanupResult.FreedMB
        TempCleanup_DeletedFiles  = $CleanupResult.DeletedFiles
        TempCleanup_SkippedFiles  = $CleanupResult.SkippedFiles
        PrintSpooler_Before       = $ServiceRecovery.PrintSpooler.StatusBefore
        PrintSpooler_After        = $ServiceRecovery.PrintSpooler.StatusAfter
        DnsCache_Before           = $ServiceRecovery.DnsCache.StatusBefore
        DnsCache_After            = $ServiceRecovery.DnsCache.StatusAfter
        OverallHealthStatus       = $Health.OverallLabel
    }

    # Tambahkan direktif sep=, di baris pertama tanpa UTF-8 BOM agar Microsoft Excel
    # otomatis memetakan setiap kolom ke sel terpisah pada seluruh pengaturan regional Windows.
    $csvLines = @('sep=,') + @($csvRecord | ConvertTo-Csv -NoTypeInformation)
    [System.IO.File]::WriteAllLines($csvPath, $csvLines, (New-Object System.Text.UTF8Encoding($false)))
    Write-AuditLog -Stage 'TAHAP-5' -Level 'SUCCESS' -Message "Laporan CSV berhasil diekspor: $csvPath"
    return $csvPath
}

<#
.SYNOPSIS
    Membuat laporan visual HTML mandiri dengan tata letak dasbor modern berbasis CSS internal.
.DESCRIPTION
    Tidak menggunakan dependensi eksternal (tanpa CDN, font eksternal, atau skrip luar)
    sehingga dapat dibuka secara offline kapan saja dan siap untuk dokumentasi portofolio.
#>
function Export-HealthHtmlReport {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ReportsDir,

        [Parameter(Mandatory = $true)]
        [string]$RunTimestamp,

        [Parameter(Mandatory = $true)]
        [string]$ExecutedAt,

        [Parameter(Mandatory = $true)]
        [string]$ExecutedBy,

        [Parameter(Mandatory = $true)]
        [psobject]$Inventory,

        [Parameter(Mandatory = $true)]
        [psobject]$CleanupResult,

        [Parameter(Mandatory = $true)]
        [psobject]$ServiceRecovery,

        [Parameter(Mandatory = $true)]
        [psobject]$Health,

        [Parameter(Mandatory = $true)]
        [string]$LogFilePath
    )

    $htmlFileName = "HealthReport_{0}_{1}.html" -f $Inventory.Hostname, $RunTimestamp
    $htmlPath     = Join-Path -Path $ReportsDir -ChildPath $htmlFileName

    # Bangun baris tabel breakdown pembersihan Temp
    $cleanupRowsHtml = New-Object System.Text.StringBuilder
    foreach ($loc in $CleanupResult.LocationBreakdown) {
        $null = $cleanupRowsHtml.AppendLine(@"
            <tr>
                <td><strong>$(ConvertTo-SafeHtml $loc.Location)</strong><br><span class="mono-sub">$(ConvertTo-SafeHtml $loc.Path)</span></td>
                <td>$($loc.DeletedFiles) berkas</td>
                <td>$($loc.SkippedFiles) berkas</td>
                <td><strong>$($loc.FreedMB) MB</strong></td>
                <td><span class="badge badge-healthy">$(ConvertTo-SafeHtml $loc.Status)</span></td>
            </tr>
"@)
    }

    $spoolerBadgeClass = switch ($ServiceRecovery.PrintSpooler.Result) {
        'Berhasil'        { 'badge-healthy' }
        'Perlu Perhatian' { 'badge-warning' }
        'Dilewati (Disabled)' { 'badge-warning' }
        default           { 'badge-critical' }
    }
    $dnsBadgeClass = if ($ServiceRecovery.DnsCache.Result -eq 'Berhasil') { 'badge-healthy' } else { 'badge-critical' }

    $ramUsedPctClamped  = [math]::Min(100, [math]::Max(0, $Inventory.RAMUsedPercent)).ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture)
    $diskUsedPctClamped = [math]::Min(100, [math]::Max(0, $Inventory.DriveC_UsedPercent)).ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture)
    $logBaseName        = [System.IO.Path]::GetFileName($LogFilePath)

    $htmlContent = @"
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>PC Health &amp; Asset Inventory - $(ConvertTo-SafeHtml $Inventory.Hostname)</title>
<style>
    :root {
        --bg-page: #f1f5f9;
        --bg-card: #ffffff;
        --bg-subtle: #f8fafc;
        --text-main: #0f172a;
        --text-muted: #64748b;
        --border-color: #e2e8f0;
        --accent-primary: #2563eb;
        --accent-dark: #1e293b;
        --healthy-bg: #dcfce7;
        --healthy-fg: #166534;
        --healthy-bar: #16a34a;
        --warning-bg: #fef3c7;
        --warning-fg: #92400e;
        --warning-bar: #d97706;
        --critical-bg: #fee2e2;
        --critical-fg: #991b1b;
        --critical-bar: #dc2626;
    }

    * { box-sizing: border-box; margin: 0; padding: 0; }

    body {
        font-family: 'Segoe UI', -apple-system, BlinkMacSystemFont, Roboto, Helvetica, Arial, sans-serif;
        background-color: var(--bg-page);
        color: var(--text-main);
        line-height: 1.5;
        padding: 28px 20px;
    }

    .container {
        max-width: 1180px;
        margin: 0 auto;
    }

    .header-banner {
        background: linear-gradient(135deg, #0f172a 0%, #1e3a8a 100%);
        color: #ffffff;
        border-radius: 14px;
        padding: 26px 30px;
        display: flex;
        flex-wrap: wrap;
        justify-content: space-between;
        align-items: center;
        gap: 18px;
        box-shadow: 0 10px 25px -5px rgba(15, 23, 42, 0.22);
        margin-bottom: 24px;
    }

    .header-title h1 {
        font-size: 1.55rem;
        font-weight: 700;
        letter-spacing: -0.02em;
        margin-bottom: 6px;
    }

    .header-meta {
        font-size: 0.875rem;
        color: #cbd5e1;
        display: flex;
        flex-wrap: wrap;
        gap: 14px;
    }

    .header-meta span strong {
        color: #ffffff;
    }

    .overall-pill {
        padding: 10px 18px;
        border-radius: 999px;
        font-size: 0.85rem;
        font-weight: 700;
        letter-spacing: 0.03em;
        text-transform: uppercase;
        display: inline-flex;
        align-items: center;
        gap: 8px;
        border: 1px solid rgba(255, 255, 255, 0.22);
    }

    .overall-healthy  { background-color: #16a34a; color: #ffffff; }
    .overall-warning  { background-color: #d97706; color: #ffffff; }
    .overall-critical { background-color: #dc2626; color: #ffffff; }

    .kpi-grid {
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
        gap: 16px;
        margin-bottom: 24px;
    }

    .kpi-card {
        background-color: var(--bg-card);
        border: 1px solid var(--border-color);
        border-radius: 12px;
        padding: 18px 20px;
        box-shadow: 0 1px 3px rgba(15, 23, 42, 0.05);
        display: flex;
        flex-direction: column;
        justify-content: space-between;
        gap: 10px;
        min-width: 0;
        overflow: hidden;
    }

    .kpi-top {
        display: flex;
        flex-wrap: wrap;
        justify-content: space-between;
        align-items: flex-start;
        gap: 8px;
    }

    .kpi-label {
        font-size: 0.78rem;
        font-weight: 600;
        text-transform: uppercase;
        letter-spacing: 0.04em;
        color: var(--text-muted);
        min-width: 0;
        flex: 1 1 auto;
    }

    .kpi-value {
        font-size: 1.55rem;
        font-weight: 700;
        color: var(--text-main);
        letter-spacing: -0.02em;
    }

    .kpi-sub {
        font-size: 0.82rem;
        color: var(--text-muted);
    }

    .progress-track {
        width: 100%;
        height: 8px;
        background-color: #e2e8f0;
        border-radius: 999px;
        overflow: hidden;
    }

    .progress-fill {
        height: 100%;
        border-radius: 999px;
    }

    .fill-healthy  { background-color: var(--healthy-bar); }
    .fill-warning  { background-color: var(--warning-bar); }
    .fill-critical { background-color: var(--critical-bar); }
    .fill-primary  { background-color: var(--accent-primary); }

    .badge {
        display: inline-block;
        padding: 3px 10px;
        border-radius: 999px;
        font-size: 0.74rem;
        font-weight: 700;
        line-height: 1.25;
        max-width: 100%;
        white-space: normal;
        text-align: center;
    }

    .badge-healthy  { background-color: var(--healthy-bg);  color: var(--healthy-fg); }
    .badge-warning  { background-color: var(--warning-bg);  color: var(--warning-fg); }
    .badge-critical { background-color: var(--critical-bg); color: var(--critical-fg); }

    .content-grid {
        display: grid;
        grid-template-columns: 1.35fr 1fr;
        gap: 20px;
        margin-bottom: 20px;
    }

    @media (max-width: 900px) {
        .content-grid { grid-template-columns: 1fr; }
    }

    .panel {
        background-color: var(--bg-card);
        border: 1px solid var(--border-color);
        border-radius: 12px;
        box-shadow: 0 1px 3px rgba(15, 23, 42, 0.05);
        overflow: hidden;
        margin-bottom: 20px;
    }

    .content-grid .panel {
        margin-bottom: 0;
    }

    .panel-header {
        background-color: var(--bg-subtle);
        border-bottom: 1px solid var(--border-color);
        padding: 14px 20px;
        display: flex;
        justify-content: space-between;
        align-items: center;
    }

    .panel-header h2 {
        font-size: 0.98rem;
        font-weight: 700;
        color: var(--accent-dark);
    }

    .panel-tag {
        font-size: 0.75rem;
        font-weight: 600;
        color: var(--text-muted);
    }

    table {
        width: 100%;
        border-collapse: collapse;
        font-size: 0.875rem;
    }

    th, td {
        padding: 11px 18px;
        text-align: left;
        border-bottom: 1px solid var(--border-color);
        vertical-align: middle;
    }

    tr:last-child td {
        border-bottom: none;
    }

    th {
        background-color: #f8fafc;
        font-size: 0.76rem;
        font-weight: 700;
        text-transform: uppercase;
        letter-spacing: 0.04em;
        color: var(--text-muted);
    }

    .spec-key {
        width: 42%;
        color: var(--text-muted);
        font-weight: 600;
    }

    .spec-val {
        color: var(--text-main);
        font-weight: 500;
    }

    .mono {
        font-family: 'Cascadia Code', Consolas, 'Courier New', monospace;
        font-size: 0.84rem;
    }

    .mono-sub {
        font-family: 'Cascadia Code', Consolas, 'Courier New', monospace;
        font-size: 0.76rem;
        color: var(--text-muted);
    }

    .governance-box {
        padding: 16px 20px;
        background-color: #f0fdf4;
        border-top: 1px solid #bbf7d0;
        font-size: 0.83rem;
        color: #166534;
    }

    .footer {
        text-align: center;
        font-size: 0.8rem;
        color: var(--text-muted);
        margin-top: 8px;
        padding: 12px 0;
    }
</style>
</head>
<body>
<div class="container">

    <header class="header-banner">
        <div class="header-title">
            <h1>1-Click PC Health &amp; Asset Inventory</h1>
            <div class="header-meta">
                <span>Perangkat: <strong>$(ConvertTo-SafeHtml $Inventory.Hostname)</strong></span>
                <span>Waktu Eksekusi: <strong>$(ConvertTo-SafeHtml $ExecutedAt)</strong></span>
                <span>Operator: <strong>$(ConvertTo-SafeHtml $ExecutedBy)</strong></span>
            </div>
        </div>
        <div class="overall-pill overall-$($Health.OverallLevel)">
            Status: $(ConvertTo-SafeHtml $Health.OverallLabel)
        </div>
    </header>

    <section class="kpi-grid">
        <div class="kpi-card">
            <div class="kpi-top">
                <span class="kpi-label">Kapasitas Dibebaskan</span>
                <span class="badge badge-healthy">Aman</span>
            </div>
            <div class="kpi-value">$($CleanupResult.FreedMB) MB</div>
            <div class="kpi-sub">$($CleanupResult.DeletedFiles) berkas dihapus &bull; $($CleanupResult.SkippedFiles) terkunci dilewati</div>
        </div>

        <div class="kpi-card">
            <div class="kpi-top">
                <span class="kpi-label">Memori RAM Tersedia</span>
                <span class="badge badge-$($Health.RamLevel)">$(ConvertTo-SafeHtml $Health.RamLabel)</span>
            </div>
            <div class="kpi-value">$($Inventory.FreeRAM_GB) / $($Inventory.TotalRAM_GB) GB</div>
            <div class="progress-track">
                <div class="progress-fill fill-$($Health.RamLevel)" style="width: $ramUsedPctClamped%;"></div>
            </div>
            <div class="kpi-sub">Terpakai $($Inventory.RAMUsedPercent)% ($($Inventory.RAMFreePercent)% tersedia)</div>
        </div>

        <div class="kpi-card">
            <div class="kpi-top">
                <span class="kpi-label">Penyimpanan Drive C:</span>
                <span class="badge badge-$($Health.DiskLevel)">$(ConvertTo-SafeHtml $Health.DiskLabel)</span>
            </div>
            <div class="kpi-value">$($Inventory.DriveC_FreeGB) / $($Inventory.DriveC_TotalGB) GB</div>
            <div class="progress-track">
                <div class="progress-fill fill-$($Health.DiskLevel)" style="width: $diskUsedPctClamped%;"></div>
            </div>
            <div class="kpi-sub">Sisa ruang $($Inventory.DriveC_FreePercent)% (Terpakai $($Inventory.DriveC_UsedGB) GB)</div>
        </div>

        <div class="kpi-card">
            <div class="kpi-top">
                <span class="kpi-label">Durasi Waktu Nyala</span>
                <span class="badge badge-$($Health.UptimeLevel)">$(ConvertTo-SafeHtml $Health.UptimeLabel)</span>
            </div>
            <div class="kpi-value" style="font-size: 1.25rem;">$(ConvertTo-SafeHtml $Inventory.SystemUptime)</div>
            <div class="kpi-sub">Boot terakhir: $(ConvertTo-SafeHtml $Inventory.LastBootTime)</div>
        </div>

        <div class="kpi-card">
            <div class="kpi-top">
                <span class="kpi-label">Windows Defender RT</span>
                <span class="badge badge-$($Health.DefenderLevel)">$(ConvertTo-SafeHtml $Health.DefenderLabel)</span>
            </div>
            <div class="kpi-value" style="font-size: 1.35rem;">$(ConvertTo-SafeHtml $Inventory.DefenderRealTimeStatus)</div>
            <div class="kpi-sub">Pemulihan Layanan: <span class="badge badge-$($Health.ServiceLevel)">$(ConvertTo-SafeHtml $Health.ServiceLabel)</span></div>
        </div>
    </section>

    <section class="content-grid">
        <div class="panel">
            <div class="panel-header">
                <h2>Spesifikasi Perangkat &amp; Inventaris Aset</h2>
                <span class="panel-tag">Hardware &amp; OS Audit</span>
            </div>
            <table>
                <tbody>
                    <tr><td class="spec-key">Nama Perangkat (Hostname)</td><td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.Hostname)</td></tr>
                    <tr><td class="spec-key">Manufaktur &amp; Model</td><td class="spec-val">$(ConvertTo-SafeHtml "$($Inventory.Manufacturer) $($Inventory.Model)")</td></tr>
                    <tr><td class="spec-key">Nomor Seri BIOS</td><td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.SerialNumber)</td></tr>
                    <tr><td class="spec-key">Sistem Operasi &amp; Build</td><td class="spec-val">$(ConvertTo-SafeHtml $Inventory.OSFullDisplay)</td></tr>
                    <tr><td class="spec-key">Kapasitas Total &amp; Sisa RAM</td><td class="spec-val">$($Inventory.TotalRAM_GB) GB Total &bull; $($Inventory.FreeRAM_GB) GB Tersedia ($($Inventory.RAMFreePercent)%)</td></tr>
                    <tr><td class="spec-key">Penyimpanan Drive C:</td><td class="spec-val">$($Inventory.DriveC_TotalGB) GB Total &bull; $($Inventory.DriveC_FreeGB) GB Bebas ($($Inventory.DriveC_FreePercent)%)</td></tr>
                    <tr><td class="spec-key">Alamat IPv4 Aktif</td><td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.IPv4Address)</td></tr>
                    <tr><td class="spec-key">Alamat MAC &amp; Adapter</td><td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.MACAddress) <span class="mono-sub">($(ConvertTo-SafeHtml $Inventory.NetworkAdapter))</span></td></tr>
                    <tr><td class="spec-key">Durasi Waktu Nyala (Uptime)</td><td class="spec-val">$(ConvertTo-SafeHtml $Inventory.SystemUptime)</td></tr>
                </tbody>
            </table>
        </div>

        <div class="panel" style="display: flex; flex-direction: column; justify-content: space-between;">
            <div>
                <div class="panel-header">
                    <h2>Keamanan &amp; Kepatuhan Endpoint</h2>
                    <span class="panel-tag">Security Audit</span>
                </div>
                <table>
                    <tbody>
                        <tr>
                            <td class="spec-key">Perlindungan Real-Time</td>
                            <td class="spec-val"><span class="badge badge-$($Health.DefenderLevel)">$(ConvertTo-SafeHtml $Inventory.DefenderRealTimeStatus)</span></td>
                        </tr>
                        <tr>
                            <td class="spec-key">Mesin Antivirus Defender</td>
                            <td class="spec-val">$(ConvertTo-SafeHtml $Inventory.DefenderAntivirusStatus)</td>
                        </tr>
                        <tr>
                            <td class="spec-key">Layanan WinDefend</td>
                            <td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.DefenderServiceStatus)</td>
                        </tr>
                        <tr>
                            <td class="spec-key">Pembaruan Signature</td>
                            <td class="spec-val mono">$(ConvertTo-SafeHtml $Inventory.DefenderSignatureUpdated)</td>
                        </tr>
                        <tr>
                            <td class="spec-key">Validasi Hak Administrator</td>
                            <td class="spec-val"><span class="badge badge-healthy">Terverifikasi</span></td>
                        </tr>
                        <tr>
                            <td class="spec-key">Folder Pribadi Pengguna</td>
                            <td class="spec-val"><span class="badge badge-healthy">Diblokir / Aman</span></td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <div class="governance-box">
                <strong>Tata Kelola Zero User-Data Touch:</strong> Pembersihan hanya menyentuh direktori sementara sistem. Direktori pribadi pengguna (<span class="mono">Documents</span>, <span class="mono">Desktop</span>, <span class="mono">Downloads</span>, <span class="mono">Pictures</span>) tidak diakses maupun diubah.
            </div>
        </div>
    </section>

    <section class="panel">
        <div class="panel-header">
            <h2>Riwayat Pemulihan Layanan Kritis</h2>
            <span class="panel-tag">Tahap 3 &bull; Service Recovery</span>
        </div>
        <table>
            <thead>
                <tr>
                    <th>Layanan / Komponen</th>
                    <th>Status Sebelum</th>
                    <th>Tindakan Pemulihan</th>
                    <th>Status Sesudah</th>
                    <th>Hasil</th>
                </tr>
            </thead>
            <tbody>
                <tr>
                    <td><strong>$(ConvertTo-SafeHtml $ServiceRecovery.PrintSpooler.ServiceName)</strong></td>
                    <td class="mono">$(ConvertTo-SafeHtml $ServiceRecovery.PrintSpooler.StatusBefore)</td>
                    <td>$(ConvertTo-SafeHtml $ServiceRecovery.PrintSpooler.Action)</td>
                    <td class="mono">$(ConvertTo-SafeHtml $ServiceRecovery.PrintSpooler.StatusAfter)</td>
                    <td><span class="badge $spoolerBadgeClass">$(ConvertTo-SafeHtml $ServiceRecovery.PrintSpooler.Result)</span></td>
                </tr>
                <tr>
                    <td><strong>$(ConvertTo-SafeHtml $ServiceRecovery.DnsCache.ServiceName)</strong></td>
                    <td class="mono">$(ConvertTo-SafeHtml $ServiceRecovery.DnsCache.StatusBefore)</td>
                    <td>$(ConvertTo-SafeHtml $ServiceRecovery.DnsCache.Action)</td>
                    <td class="mono">$(ConvertTo-SafeHtml $ServiceRecovery.DnsCache.StatusAfter)</td>
                    <td><span class="badge $dnsBadgeClass">$(ConvertTo-SafeHtml $ServiceRecovery.DnsCache.Result)</span></td>
                </tr>
            </tbody>
        </table>
    </section>

    <section class="panel">
        <div class="panel-header">
            <h2>Ringkasan Pembersihan Berkas Sementara Aman</h2>
            <span class="panel-tag">Tahap 2 &bull; System Temp Cleanup</span>
        </div>
        <table>
            <thead>
                <tr>
                    <th>Direktori Target</th>
                    <th>Berkas Dihapus</th>
                    <th>Dilewati (Terkunci)</th>
                    <th>Kapasitas Dibebaskan</th>
                    <th>Status</th>
                </tr>
            </thead>
            <tbody>
                $($cleanupRowsHtml.ToString())
            </tbody>
        </table>
    </section>

    <footer class="footer">
        Dihasilkan otomatis oleh <strong>1-Click PC Health &amp; Asset Inventory</strong> &bull; Log Audit: <span class="mono">logs/$(ConvertTo-SafeHtml $logBaseName)</span>
    </footer>

</div>
</body>
</html>
"@

    [System.IO.File]::WriteAllText($htmlPath, $htmlContent, (New-Object System.Text.UTF8Encoding($false)))
    Write-AuditLog -Stage 'TAHAP-5' -Level 'SUCCESS' -Message "Laporan HTML mandiri berhasil dibuat: $htmlPath"
    return $htmlPath
}

#endregion

#region Orkestrasi Eksekusi Utama

function Invoke-Main {
    [CmdletBinding()]
    param ()

    $projectRoot  = Split-Path -Parent $PSScriptRoot
    $hostname     = $env:COMPUTERNAME
    $runTimestamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $executedAt   = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'

    # Tahap 1: Validasi Prasyarat
    $prereq = Initialize-Prerequisites -ProjectRoot $projectRoot -Hostname $hostname -RunTimestamp $runTimestamp
    if (-not $prereq.IsValid) {
        exit 1
    }

    try {
        # Tahap 2: Pembersihan Sistem yang Aman
        $cleanupResult = Invoke-SafeSystemCleanup

        # Tahap 3: Pemulihan Layanan Kritis
        $serviceRecovery = Invoke-CriticalServiceRecovery

        # Tahap 4: Pengumpulan Data Inventaris Aset
        $inventory = Get-AssetInventoryData

        # Evaluasi Status Kesehatan Sistem
        $health = Get-SystemHealthAssessment -Inventory $inventory -ServiceRecovery $serviceRecovery

        # Tahap 5: Ekspor Laporan CSV, HTML, dan Log Audit
        $csvPath  = Export-InventoryCsv -ReportsDir $prereq.ReportsDir -RunTimestamp $runTimestamp -Inventory $inventory -CleanupResult $cleanupResult -ServiceRecovery $serviceRecovery -Health $health
        $htmlPath = Export-HealthHtmlReport -ReportsDir $prereq.ReportsDir -RunTimestamp $runTimestamp -ExecutedAt $executedAt -ExecutedBy $prereq.ExecutedBy -Inventory $inventory -CleanupResult $cleanupResult -ServiceRecovery $serviceRecovery -Health $health -LogFilePath $prereq.LogFile

        Write-AuditLog -Stage 'SELESAI' -Level 'SUCCESS' -Message "Seluruh rangkaian eksekusi selesai dengan status keseluruhan: $($health.OverallLabel)."
        Write-Host ""
        Write-Host "Ringkasan Output:" -ForegroundColor White
        Write-Host "  - Laporan CSV  : $csvPath" -ForegroundColor Gray
        Write-Host "  - Laporan HTML : $htmlPath" -ForegroundColor Gray
        Write-Host "  - Log Audit    : $($prereq.LogFile)" -ForegroundColor Gray
        Write-Host ""

        if ($OpenReport) {
            Start-Process -FilePath $htmlPath
        }
    }
    catch {
        Write-AuditLog -Stage 'FATAL' -Level 'ERROR' -Message "Terjadi kesalahan fatal selama eksekusi: $($_.Exception.Message)"
        exit 1
    }
}

Invoke-Main

#endregion
