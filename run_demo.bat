@echo off
setlocal EnableExtensions
pushd "%~dp0"

where docker >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker CLI was not found on PATH. Install Docker Desktop first.
    popd
    exit /b 1
)

docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker daemon is not running. Start Docker Desktop first and re-run run_demo.bat.
    popd
    exit /b 1
)

echo Building and starting Faculty Timetable Optimizer container...
docker compose up --build -d
if errorlevel 1 (
    echo [ERROR] docker compose up failed.
    popd
    exit /b 1
)

echo Waiting for http://localhost:8010/api/health ...
set /a HEALTH_WAIT=0
:wait_health
curl.exe --noproxy "*" -fsS http://127.0.0.1:8010/api/health >nul 2>&1
if not errorlevel 1 goto :app_ready
set /a HEALTH_WAIT+=1
if %HEALTH_WAIT% GEQ 60 (
    echo [ERROR] Timed out waiting for /api/health on http://localhost:8010.
    docker compose logs --tail 50
    popd
    exit /b 1
)
ping -n 2 127.0.0.1 >nul
goto :wait_health

:app_ready
echo Faculty Timetable Optimizer is running at http://localhost:8010
echo Logs: docker compose logs -f
echo Stop: docker compose down

if /I not "%~1"=="--no-browser" (
    start "" "http://localhost:8010"
)

popd
exit /b 0
