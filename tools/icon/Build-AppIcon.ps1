# Draws the app icon (a joystick standing on the knob of an "on" toggle switch) and writes
#   src\HotasController.App\Assets\app.ico       16 to 256 px, embedded in the exe
#   src\HotasController.App\Assets\app-icon.png  512 px, for the README or a release page
# Usage (Windows PowerShell 5.1, which ships WPF):
#   powershell -NoProfile -STA -ExecutionPolicy Bypass -File tools\icon\Build-AppIcon.ps1
# Each size is drawn from the vector shapes rather than scaled down from one bitmap, which keeps
# the 16 and 24 px frames sharp. The design grid is 256 x 256 units.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase

$assets = Join-Path $PSScriptRoot '..\..\src\HotasController.App\Assets' | Resolve-Path
$icoSizes = 16, 20, 24, 32, 40, 48, 64, 128, 256

# Helper names avoid built-in aliases (for example R is Invoke-History), which win over functions.
function New-IconBrush([string]$hex) {
    $b = (New-Object System.Windows.Media.BrushConverter).ConvertFromString($hex); $b.Freeze(); $b
}
function New-IconRect([double]$x, [double]$y, [double]$w, [double]$h) { New-Object System.Windows.Rect($x, $y, $w, $h) }
function New-IconPoint([double]$x, [double]$y) { New-Object System.Windows.Point($x, $y) }

$light = New-IconBrush '#EEF2F6'
$steel = New-IconBrush '#A9B4BF'
$green = New-IconBrush '#22B26B'
$dark  = New-IconBrush '#1C232B'
$mark  = New-IconBrush '#B3FFFFFF'
$ring  = New-Object System.Windows.Media.Pen($dark, 6); $ring.Freeze()

function Draw-Icon($dc) {
    $top = [System.Windows.Media.ColorConverter]::ConvertFromString('#3A4756')
    $bottom = [System.Windows.Media.ColorConverter]::ConvertFromString('#1C232B')
    $bg = New-Object System.Windows.Media.LinearGradientBrush($top, $bottom, 90); $bg.Freeze()
    $dc.DrawRoundedRectangle($bg, $null, (New-IconRect 8 8 240 240), 52, 52)
    # switch track (on) with the "I" mark
    $dc.DrawRoundedRectangle($green, $null, (New-IconRect 28 152 200 64), 32, 32)
    $dc.DrawRoundedRectangle($mark, $null, (New-IconRect 62 170 10 28), 5, 5)
    # joystick: shaft, grip, hat button
    $dc.DrawRectangle($steel, $null, (New-IconRect 187 98 14 80))
    $dc.DrawRoundedRectangle($light, $null, (New-IconRect 166 36 56 84), 26, 26)
    $dc.DrawEllipse($green, $null, (New-IconPoint 194 60), 9, 9)
    # knob, which is also the stick's base
    $dc.DrawEllipse($light, $ring, (New-IconPoint 194 184), 28, 28)
}

function Render-Icon([int]$size) {
    $v = New-Object System.Windows.Media.DrawingVisual
    $dc = $v.RenderOpen()
    $k = $size / 256.0
    $dc.PushTransform((New-Object System.Windows.Media.ScaleTransform($k, $k)))
    Draw-Icon $dc
    $dc.Pop(); $dc.Close()
    $bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($size, $size, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($v); $bmp.Freeze(); $bmp
}

function Get-PngBytes($bitmap) {
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $ms = New-Object System.IO.MemoryStream; $enc.Save($ms); $ms.ToArray()
}

# Classic ICO frame (BITMAPINFOHEADER, bottom-up straight-alpha BGRA, empty AND mask). Frames
# below 256 px use this because some Windows readers mis-render PNG frames at small sizes.
function Get-DibBytes($bitmap) {
    $s = $bitmap.PixelWidth
    $bgra = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap($bitmap, [System.Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $pixels = New-Object byte[] ($s * $s * 4)
    $bgra.CopyPixels($pixels, $s * 4, 0)
    $ms = New-Object System.IO.MemoryStream
    $w = New-Object System.IO.BinaryWriter $ms
    $w.Write([UInt32]40); $w.Write([Int32]$s); $w.Write([Int32]($s * 2))
    $w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]0); $w.Write([UInt32]0)
    $w.Write([Int32]0); $w.Write([Int32]0); $w.Write([UInt32]0); $w.Write([UInt32]0)
    for ($y = $s - 1; $y -ge 0; $y--) { $w.Write($pixels, $y * $s * 4, $s * 4) }
    $w.Write((New-Object byte[] ([int]([math]::Ceiling($s / 32) * 4) * $s)))
    $w.Flush(); $ms.ToArray()
}

$frames = foreach ($s in $icoSizes) {
    $bmp = Render-Icon $s
    $data = if ($s -ge 256) { Get-PngBytes $bmp } else { Get-DibBytes $bmp }
    , @($s, $data)
}

$ico = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $ico
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]$frames.Count)
$offset = 6 + 16 * $frames.Count
foreach ($f in $frames) {
    $dim = if ($f[0] -ge 256) { 0 } else { $f[0] }
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([UInt16]1); $w.Write([UInt16]32)
    $w.Write([UInt32]$f[1].Length); $w.Write([UInt32]$offset)
    $offset += $f[1].Length
}
foreach ($f in $frames) { $w.Write([byte[]]$f[1]) }
$w.Flush()
[System.IO.File]::WriteAllBytes((Join-Path $assets 'app.ico'), $ico.ToArray())
[System.IO.File]::WriteAllBytes((Join-Path $assets 'app-icon.png'), (Get-PngBytes (Render-Icon 512)))
"Wrote app.ico ($($icoSizes -join ', ') px) and app-icon.png (512 px) to $assets"
