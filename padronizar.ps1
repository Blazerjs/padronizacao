# ============================================================
# Padronizacao de notebooks - Vertical Up Offshore
# Executar como Administrador
# Ordem: AnyDesk > PDFgear > Plano de fundo > Office
# ============================================================

# ---- CONFIGURE AQUI ----------------------------------------
$Usuario = "Blazerjs"
$Repo    = "padronizacao"

$Base         = "https://raw.githubusercontent.com/$Usuario/$Repo/main"
$WallpaperUrl = "$Base/wallpaper.png"
$OfficeUrl    = "$Base/OfficeSetup.exe"

# Programas instalados via winget (na ordem)
$Programas = @(
    "AnyDesk.AnyDesk",
    "PDFgear.PDFgear"
)
# ------------------------------------------------------------

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # downloads muito mais rapidos no PS 5.1

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Host "Execute o PowerShell como ADMINISTRADOR." -ForegroundColor Red
    exit 1
}

$Pasta = "C:\Padrao"
New-Item -ItemType Directory -Path $Pasta -Force | Out-Null
Start-Transcript -Path "$Pasta\log_$(Get-Date -Format yyyyMMdd_HHmm).txt" | Out-Null

$Falhas = @()

# Baixa um arquivo e confere se e mesmo um .exe ou .png
# (evita tratar pagina de login/bloqueio como se fosse o arquivo)
function Baixar-Arquivo {
    param([string]$Url, [string]$Destino, [string]$Tipo)

    Invoke-WebRequest -Uri $Url -OutFile $Destino -UseBasicParsing

    $fs  = [IO.File]::OpenRead($Destino)
    $buf = New-Object byte[] 4
    $null = $fs.Read($buf, 0, 4)
    $fs.Close()

    $ok = $false
    if ($Tipo -eq "exe") { $ok = ($buf[0] -eq 0x4D -and $buf[1] -eq 0x5A) }
    if ($Tipo -eq "png") { $ok = ($buf[0] -eq 0x89 -and $buf[1] -eq 0x50 -and $buf[2] -eq 0x4E -and $buf[3] -eq 0x47) }

    if (-not $ok) {
        Remove-Item $Destino -Force -ErrorAction SilentlyContinue
        throw "O link nao devolveu um arquivo $Tipo valido (404, login ou bloqueio): $Url"
    }
}

# Tipo usado para trocar o wallpaper (so define uma vez)
if (-not ([System.Management.Automation.PSTypeName]'Wallpaper').Type) {
Add-Type @"
using System.Runtime.InteropServices;
public class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@
}

# ---- 1. AnyDesk e PDFgear via winget -----------------------
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "winget nao encontrado. Atualize o 'Instalador de Aplicativo' na Microsoft Store." -ForegroundColor Red
    $Falhas += "winget ausente (AnyDesk e PDFgear nao instalados)"
} else {
    foreach ($app in $Programas) {
        Write-Host "Instalando $app ..." -ForegroundColor Cyan
        winget install --id $app --exact --silent --accept-package-agreements --accept-source-agreements
        # -1978335189 = ja instalado / sem atualizacao
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne -1978335189) {
            Write-Host "Falha ao instalar: $app (codigo $LASTEXITCODE)" -ForegroundColor Yellow
            $Falhas += "$app (codigo $LASTEXITCODE)"
        }
    }
}

# ---- 2. Wallpaper padrao -----------------------------------
Write-Host "Aplicando wallpaper..." -ForegroundColor Cyan
try {
    $Wallpaper = "$Pasta\wallpaper.png"
    Baixar-Arquivo -Url $WallpaperUrl -Destino $Wallpaper -Tipo "png"

    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name Wallpaper      -Value $Wallpaper
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name WallpaperStyle -Value "10"
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name TileWallpaper  -Value "0"

    [Wallpaper]::SystemParametersInfo(20, 0, $Wallpaper, 3) | Out-Null
    Write-Host "Wallpaper aplicado." -ForegroundColor Green
} catch {
    Write-Host "Erro no wallpaper: $_" -ForegroundColor Yellow
    $Falhas += "Wallpaper"
}

# ---- 3. Office (instalador proprio) ------------------------
Write-Host "Instalando Microsoft Office ..." -ForegroundColor Cyan
try {
    # Fecha instalador de execucao anterior (evita "arquivo em uso")
    Get-Process -Name "OfficeSetup*", "OfficeClickToRun" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Remove-Item "$Pasta\OfficeSetup*.exe" -Force -ErrorAction SilentlyContinue

    # Nome unico a cada execucao
    $office = "$Pasta\OfficeSetup_$(Get-Date -Format HHmmss).exe"
    Baixar-Arquivo -Url $OfficeUrl -Destino $office -Tipo "exe"
    Start-Process -FilePath $office -Wait
    Write-Host "Instalador do Office finalizado." -ForegroundColor Green
} catch {
    Write-Host "Erro no Office: $_" -ForegroundColor Yellow
    $Falhas += "Office"
}

# ---- Resumo ------------------------------------------------
Write-Host ""
if ($Falhas.Count -eq 0) {
    Write-Host "Padronizacao concluida sem erros!" -ForegroundColor Green
} else {
    Write-Host "Padronizacao concluida com pendencias:" -ForegroundColor Yellow
    $Falhas | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}
Stop-Transcript | Out-Null
