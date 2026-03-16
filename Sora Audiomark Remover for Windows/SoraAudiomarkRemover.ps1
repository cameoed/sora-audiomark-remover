Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Show-Message {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,
        [string]$Title = "Sora Audiomark Remover",
        [ValidateSet("Info", "Error")]
        [string]$Kind = "Info"
    )

    Add-Type -AssemblyName System.Windows.Forms
    $icon = if ($Kind -eq "Error") {
        [System.Windows.Forms.MessageBoxIcon]::Error
    } else {
        [System.Windows.Forms.MessageBoxIcon]::Information
    }
    [void][System.Windows.Forms.MessageBox]::Show(
        $Text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        $icon
    )
}

function Show-DownloadPrompt {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,
        [string]$Title = "Sora Audiomark Remover"
    )

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.ClientSize = New-Object System.Drawing.Size(460, 235)
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $false
    $form.TopMost = $true

    $body = New-Object System.Windows.Forms.Label
    $body.Location = New-Object System.Drawing.Point(18, 18)
    $body.Size = New-Object System.Drawing.Size(424, 150)
    $body.Text = $Text
    $body.AutoSize = $false

    $downloadButton = New-Object System.Windows.Forms.Button
    $downloadButton.Text = "Download FFmpeg"
    $downloadButton.Size = New-Object System.Drawing.Size(145, 32)
    $downloadButton.Location = New-Object System.Drawing.Point(216, 183)
    $downloadButton.DialogResult = [System.Windows.Forms.DialogResult]::OK

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = "Cancel"
    $cancelButton.Size = New-Object System.Drawing.Size(105, 32)
    $cancelButton.Location = New-Object System.Drawing.Point(337, 183)
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $form.Controls.Add($body)
    $form.Controls.Add($downloadButton)
    $form.Controls.Add($cancelButton)
    $form.AcceptButton = $downloadButton
    $form.CancelButton = $cancelButton

    return $form.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK
}

function Get-DownloadsPath {
    $downloadsPath = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Downloads"
    if (-not (Test-Path -LiteralPath $downloadsPath -PathType Container)) {
        throw "Downloads folder not found: $downloadsPath"
    }
    return $downloadsPath
}

function Get-InputPath {
    param(
        [string[]]$Arguments,
        [string]$DownloadsPath
    )

    if ($Arguments.Count -gt 0 -and $Arguments[0]) {
        $candidate = $Arguments[0]
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = "Select a video file"
    $dialog.InitialDirectory = $DownloadsPath
    $dialog.Filter = "Video files|*.mp4;*.mov;*.mkv;*.avi;*.m4v;*.webm;*.wmv;*.ts;*.mts;*.m2ts;*.flv|All files|*.*"
    $dialog.Multiselect = $false

    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        return $null
    }

    return $dialog.FileName
}

function Get-OutputPath {
    param([string]$DownloadsPath)

    $dash = [char]0x2013
    $index = 1
    while ($true) {
        $outputPath = Join-Path $DownloadsPath ("Sora {0:D2} {1} no audiomark.mov" -f $index, $dash)
        if (-not (Test-Path -LiteralPath $outputPath)) {
            return $outputPath
        }
        $index += 1
    }
}

function Get-AppDataRoot {
    $appDataRoot = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "Sora Audiomark Remover"
    New-Item -ItemType Directory -Force -Path $appDataRoot | Out-Null
    return $appDataRoot
}

function Get-FfmpegPath {
    param([string]$AppDataRoot)

    $managedPath = Join-Path $AppDataRoot "ffmpeg\ffmpeg.exe"
    if (Test-Path -LiteralPath $managedPath -PathType Leaf) {
        return $managedPath
    }

    $command = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    return $null
}

function Install-ManagedFfmpeg {
    param([string]$AppDataRoot)

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $downloadUrl = "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip"
    $managedDir = Join-Path $AppDataRoot "ffmpeg"
    $managedPath = Join-Path $managedDir "ffmpeg.exe"
    $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("sora-ffmpeg-" + [guid]::NewGuid().ToString("N"))
    $zipPath = Join-Path $tempRoot "ffmpeg.zip"
    $state = [pscustomobject]@{
        DownloadCompleted = $false
        DownloadError = $null
        DownloadCancelled = $false
    }
    $webClient = $null

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Setting up FFmpeg"
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.ClientSize = New-Object System.Drawing.Size(470, 205)
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ControlBox = $false
    $form.ShowInTaskbar = $false
    $form.TopMost = $true

    $titleLabel = New-Object System.Windows.Forms.Label
    $titleLabel.Location = New-Object System.Drawing.Point(18, 16)
    $titleLabel.Size = New-Object System.Drawing.Size(434, 24)
    $titleLabel.Font = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
    $titleLabel.Text = "Setting up FFmpeg for the first time"

    $statusLabel = New-Object System.Windows.Forms.Label
    $statusLabel.Location = New-Object System.Drawing.Point(18, 54)
    $statusLabel.Size = New-Object System.Drawing.Size(434, 22)
    $statusLabel.Text = "Downloading FFmpeg..."

    $detailLabel = New-Object System.Windows.Forms.Label
    $detailLabel.Location = New-Object System.Drawing.Point(18, 80)
    $detailLabel.Size = New-Object System.Drawing.Size(434, 46)
    $detailLabel.Text = "This usually takes under a minute. The app will continue automatically when setup is finished."

    $progressBar = New-Object System.Windows.Forms.ProgressBar
    $progressBar.Location = New-Object System.Drawing.Point(18, 132)
    $progressBar.Size = New-Object System.Drawing.Size(434, 20)
    $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
    $progressBar.Minimum = 0
    $progressBar.Maximum = 100
    $progressBar.Value = 0

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = "Cancel"
    $cancelButton.Size = New-Object System.Drawing.Size(104, 31)
    $cancelButton.Location = New-Object System.Drawing.Point(348, 164)
    $cancelButton.add_Click({
        $state.DownloadCancelled = $true
        $cancelButton.Enabled = $false
        $statusLabel.Text = "Cancelling..."
        $detailLabel.Text = "Please wait while setup stops."
        if ($webClient) {
            $webClient.CancelAsync()
        }
    })

    $form.Controls.Add($titleLabel)
    $form.Controls.Add($statusLabel)
    $form.Controls.Add($detailLabel)
    $form.Controls.Add($progressBar)
    $form.Controls.Add($cancelButton)

    try {
        New-Item -ItemType Directory -Force -Path $managedDir | Out-Null
        New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

        $form.Show()
        $form.Refresh()
        [System.Windows.Forms.Application]::DoEvents()

        $webClient = New-Object System.Net.WebClient
        $webClient.Headers.Add("User-Agent", "Sora Audiomark Remover/1.0")
        $webClient.add_DownloadProgressChanged({
            param($sender, $eventArgs)

            $progressBar.Value = [Math]::Max(0, [Math]::Min(100, $eventArgs.ProgressPercentage))
            $statusLabel.Text = "Downloading FFmpeg... $($eventArgs.ProgressPercentage)%"
        })
        $webClient.add_DownloadFileCompleted({
            param($sender, $eventArgs)

            if ($eventArgs.Cancelled -or $state.DownloadCancelled) {
                $state.DownloadError = [System.OperationCanceledException]::new("FFmpeg download was cancelled.")
            } elseif ($eventArgs.Error) {
                $state.DownloadError = $eventArgs.Error
            }

            $state.DownloadCompleted = $true
        })

        $webClient.DownloadFileAsync([uri]$downloadUrl, $zipPath)
        while (-not $state.DownloadCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 100
        }

        if ($state.DownloadError) {
            if ($state.DownloadError -is [System.OperationCanceledException]) {
                return $null
            }
            throw $state.DownloadError
        }

        Unblock-File -LiteralPath $zipPath -ErrorAction SilentlyContinue

        $statusLabel.Text = "Installing FFmpeg..."
        $detailLabel.Text = "Finishing setup. This usually takes just a few seconds."
        $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
        $progressBar.MarqueeAnimationSpeed = 30
        $cancelButton.Enabled = $false
        $form.Refresh()
        [System.Windows.Forms.Application]::DoEvents()

        $archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            $downloadedFfmpeg = $archive.Entries | Where-Object { $_.FullName -like "*/bin/ffmpeg.exe" } | Select-Object -First 1
            if (-not $downloadedFfmpeg) {
                throw "Downloaded archive did not contain ffmpeg.exe."
            }

            $entryStream = $downloadedFfmpeg.Open()
            try {
                $outputStream = [System.IO.File]::Open($managedPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                try {
                    $entryStream.CopyTo($outputStream)
                } finally {
                    $outputStream.Dispose()
                }
            } finally {
                $entryStream.Dispose()
            }
        } finally {
            $archive.Dispose()
        }

        Unblock-File -LiteralPath $managedPath -ErrorAction SilentlyContinue

        $versionOutput = & $managedPath -version 2>$null
        if (-not $versionOutput) {
            throw "Downloaded ffmpeg.exe could not be started."
        }

        $statusLabel.Text = "FFmpeg is ready."
        $detailLabel.Text = "Starting your video now..."
        $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
        $progressBar.Value = 100
        $form.Refresh()
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 350

        return $managedPath
    } finally {
        if ($webClient) {
            $webClient.Dispose()
        }
        if ($form.Visible) {
            $form.Close()
        }
        $form.Dispose()
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Ffmpeg {
    param(
        [string]$FfmpegPath,
        [string]$InputPath,
        [string]$OutputPath
    )

    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $FfmpegPath
    $psi.UseShellExecute = $false
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardOutput = $true
    $psi.CreateNoWindow = $true

    $arguments = @(
        "-hide_banner",
        "-loglevel", "error",
        "-y",
        "-i", $InputPath,
        "-map", "0",
        "-c:v", "copy",
        "-c:a", "alac",
        "-ar", "48000",
        "-c:s", "copy",
        "-movflags", "+faststart",
        $OutputPath
    )

    foreach ($argument in $arguments) {
        [void]$psi.ArgumentList.Add($argument)
    }

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $psi
    [void]$process.Start()

    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()

    if ($process.ExitCode -ne 0) {
        $details = $stderr.Trim()
        if (-not $details) {
            $details = "ffmpeg exited with code $($process.ExitCode)."
        }
        throw $details
    }

    return $OutputPath
}

try {
    $downloadsPath = Get-DownloadsPath
    $appDataRoot = Get-AppDataRoot

    try {
        Start-Process explorer.exe $downloadsPath | Out-Null
    } catch {
    }

    $inputPath = Get-InputPath -Arguments $args -DownloadsPath $downloadsPath
    if (-not $inputPath) {
        exit 0
    }

    $outputPath = Get-OutputPath -DownloadsPath $downloadsPath
    $ffmpegPath = Get-FfmpegPath -AppDataRoot $appDataRoot

    if (-not $ffmpegPath) {
        $shouldDownload = Show-DownloadPrompt -Text (
            "This app needs FFmpeg, a small video helper, before it can process your file.`r`n`r`n" +
            "Would you like the app to download it now?`r`n`r`n" +
            "What happens next:`r`n" +
            "1. A Windows FFmpeg build is downloaded`r`n" +
            "2. It is saved just for this app in your local app data folder`r`n" +
            "3. Future runs use it automatically`r`n`r`n" +
            "You only need to do this once."
        )

        if (-not $shouldDownload) {
            exit 0
        }

        try {
            $ffmpegPath = Install-ManagedFfmpeg -AppDataRoot $appDataRoot
            if (-not $ffmpegPath) {
                exit 0
            }
        } catch {
            Show-Message -Kind Error -Text (
                "FFmpeg could not be downloaded automatically.`n`n" +
                "Please check your internet connection and try again.`n`n" +
                "If you would rather install it yourself, install FFmpeg so that ffmpeg.exe is available on your PATH, then reopen the app.`n`n" +
                "Details:`n" + $_.Exception.Message
            )
            exit 1
        }
    }

    [void](Invoke-Ffmpeg -FfmpegPath $ffmpegPath -InputPath $inputPath -OutputPath $outputPath)
    exit 0
} catch {
    Show-Message -Kind Error -Text $_.Exception.Message
    exit 1
}
