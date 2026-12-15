@echo off
set CSC=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
"%CSC%" /nologo /optimize /target:winexe ^
  /reference:System.Windows.Forms.dll ^
  /reference:System.Drawing.dll ^
  /reference:System.Web.Extensions.dll ^
  /out:"%~dp0LelaRemote.exe" "%~dp0LelaRemoteWin.cs"
if errorlevel 1 exit /b 1
echo Build OK: %~dp0LelaRemote.exe
