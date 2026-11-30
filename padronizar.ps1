# ============================================================
# Padronizacao de notebooks - Vertical Up Offshore
# Executar como Administrador
# Ordem: AnyDesk > PDFgear > Plano de fundo > Office
# ============================================================

# ---- CONFIGURE AQUI ----------------------------------------
$Usuario = "Blazerjs"
$Repo    = "padronizacao"

# Wallpaper no GitHub
$WallpaperUrl = "https://raw.githubusercontent.com/$Usuario/$Repo/main/wallpaper.png"

# Office em outro local (GitLab). Ajuste o grupo/projeto se for diferente.
$OfficeUrl    = "https://gitlab.com/JsDevlop-grupo/padronizacao/-/raw/main/OfficeSetup.exe"

# Programas instalados via winget (na ordem)
$Programas = @(
    "AnyDesk.AnyDesk",
    "PDFgear.PDFgear"
)
# ------------------------------------------------------------

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Host "Execute o PowerShell como ADMINISTRADOR." -ForegroundColor Red
    exit 1
}

$Pasta = "C:\Padrao"
New-Item -ItemType Directory -Path $Pasta -Force | Out-Null
Start-Transcript -Path "$Pasta\log_$(Get-Date -Format yyyyMMdd_HHmm).txt" | Out-Null

# ---- 1. AnyDesk e PDFgear via winget -----------------------
foreach ($app in $Programas) {
    Write-Host "Instalando $app ..." -ForegroundColor Cyan
    winget install --id $app --exact --silent --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Falha ou ja instalado: $app (codigo $LASTEXITCODE)" -ForegroundColor Yellow
    }
}

# ---- 2. Wallpaper padrao -----------------------------------
Write-Host "Aplicando wallpaper..." -ForegroundColor Cyan
try {
    $Wallpaper = "$Pasta\wallpaper.png"
    Invoke-WebRequest -Uri $WallpaperUrl -OutFile $Wallpaper -UseBasicParsing

    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name WallpaperStyle -Value "10"
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name TileWallpaper -Value "0"

    Add-Type @"
using System.Runtime.InteropServices;
public class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@
    [Wallpaper]::SystemParametersInfo(20, 0, $Wallpaper, 3) | Out-Null
    Write-Host "Wallpaper aplicado." -ForegroundColor Green
} catch {
    Write-Host "Erro ao aplicar o wallpaper: $_" -ForegroundColor Yellow
}

# ---- 3. Office (instalador proprio) ------------------------
Write-Host "Instalando Microsoft Office ..." -ForegroundColor Cyan
try {
    $office = "$Pasta\OfficeSetup.exe"
    Invoke-WebRequest -Uri $OfficeUrl -OutFile $office -UseBasicParsing
    Start-Process -FilePath $office -Wait
      Write-Host "Instalador do Office finalizado." -ForegroundColor Green
} catch {
    Write-Host "Erro ao instalar o Office: $_" -ForegroundColor Yellow
}

Write-Host "Padronizacao concluida!" -ForegroundColor Green
Stop-Transcript | Out-Null
