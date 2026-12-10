@echo off
setlocal
rem Run harness with Git Bash. The bash on the PATH of PowerShell / cmd is often WSL (System32\bash.exe).
set "HB=%HARNESS_BASH%"
if not defined HB for /f "delims=" %%G in ('where git 2^>nul') do (
  if not defined HB if exist "%%~dpG..\bin\bash.exe" set "HB=%%~dpG..\bin\bash.exe"
  if not defined HB if exist "%%~dpG..\..\bin\bash.exe" set "HB=%%~dpG..\..\bin\bash.exe"
)
if not defined HB if exist "%ProgramFiles%\Git\bin\bash.exe" set "HB=%ProgramFiles%\Git\bin\bash.exe"
if not defined HB set "HB=bash"
"%HB%" "%~dp0harness" %*
exit /b %ERRORLEVEL%
