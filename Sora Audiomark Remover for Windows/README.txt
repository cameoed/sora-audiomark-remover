Sora Audiomark Remover for Windows

Files:
- Sora Audiomark Remover.cmd
- SoraAudiomarkRemover.ps1

Behavior:
- Opens Downloads in Explorer.
- Uses a dropped file path if one is provided.
- Otherwise prompts for a video file.
- If ffmpeg is not already available, offers a one-time in-app download and stores it just for this app in Local AppData.
- Writes `Sora 01 – no audiomark.mov` to Downloads, or `Sora 02 – no audiomark.mov`, `Sora 03 – no audiomark.mov`, etc. if needed.
- Runs:
  ffmpeg -hide_banner -loglevel error -y -i INPUT -map 0 -c:v copy -c:a alac -ar 48000 -c:s copy -movflags +faststart OUTPUT

Usage:
- Double-click "Sora Audiomark Remover.cmd"
- Or drag a video file onto it
