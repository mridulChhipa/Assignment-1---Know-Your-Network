@echo off
setlocal enabledelayedexpansion
REM ============================================================================
REM  A2.1 - traceroute to the OFF-CAMPUS targets only.
REM  Batch equivalent of scripts\Trace-All.ps1, same flags: -d -4
REM
REM  Usage (redirect stdout yourself):
REM      Trace-External.bat "Music Room" > "A2 - Music Room - External.md"
REM
REM  Progress goes to stderr, so you still see it while stdout is redirected.
REM  Hop output is passed through verbatim - do not tidy it, the timeouts and
REM  the "Unable to resolve" lines are results.
REM ============================================================================

set "LOCATION=%~1"
if "%LOCATION%"=="" set "LOCATION=<location not given>"

REM Same off-campus list as $offCampus in scripts\Trace-All.ps1.
REM T3, T4 and T5 from the fixed-target table are all in here.
set HOSTS=www.iitb.ac.in www.mit.edu 8.8.8.8 1.1.1.1 www.google.com www.jnu.ac.in www.isid.ac.in www.aiims.edu www.nta.ac.in ncert.nic.in

echo # A2.1 external traceroutes
echo # where   : %LOCATION%
echo # when    : %DATE% %TIME%
echo # command : tracert -d -4 ^<host^>
echo #
echo # default route at the time of the run (interface IP and gateway):
route print -4 0.0.0.0 | findstr /c:"0.0.0.0"
echo.

for %%H in (%HOSTS%) do (
    echo   tracert %%H ... 1>&2
    tracert -d -4 %%H
    echo.
)

echo   done 1>&2
endlocal
