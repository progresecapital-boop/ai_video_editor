$ErrorActionPreference = "Stop"

$url = "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip"
$zipPath = "ffmpeg.zip"
$extractPath = "ffmpeg_temp"
$destDir = "assets/bin"
$destFile = "$destDir/ffmpeg.exe"

# Create assets/bin if it doesn't exist
if (!(Test-Path -Path $destDir)) {
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
}

if (Test-Path -Path $destFile) {
    Write-Host "ffmpeg.exe already exists in $destDir. Skipping download."
    exit 0
}

Write-Host "Downloading FFmpeg from $url..."
Invoke-WebRequest -Uri $url -OutFile $zipPath

Write-Host "Extracting..."
Expand-Archive -Path $zipPath -DestinationPath $extractPath -Force

Write-Host "Locating ffmpeg.exe..."
$ffmpegBinary = Get-ChildItem -Path $extractPath -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1

if ($ffmpegBinary) {
    Write-Host "Found ffmpeg.exe at $($ffmpegBinary.FullName)"
    Move-Item -Path $ffmpegBinary.FullName -Destination $destFile -Force
    Write-Host "Moved to $destFile"
} else {
    Write-Error "Could not find ffmpeg.exe in the downloaded archive."
}

Write-Host "Cleaning up..."
Remove-Item -Path $zipPath -Force
Remove-Item -Path $extractPath -Recurse -Force

Write-Host "FFmpeg setup complete!"
