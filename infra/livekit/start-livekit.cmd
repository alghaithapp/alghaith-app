@echo off
REM Start local LiveKit server for Alghaith voice calls
cd /d "%~dp0"
if not exist "bin\livekit-server.exe" (
  echo Missing bin\livekit-server.exe — download from GitHub livekit releases.
  exit /b 1
)
start "Alghaith LiveKit" /MIN "bin\livekit-server.exe" --config livekit.yaml
echo LiveKit starting on :7880
