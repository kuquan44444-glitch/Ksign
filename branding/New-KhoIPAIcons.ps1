
param([string]$Root = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$dir = Join-Path $Root 'Ksign/Resources/Assets.xcassets/AppIcon.appiconset'
$source = Join-Path $dir 'Ksign-default.png'
$output = Join-Path $dir 'KhoIPASign.png'
$original = [Drawing.Bitmap]::new($source)
if($original.Width -ne 1024 -or $original.Height -ne 1024){throw 'Unexpected upstream icon size'}
$canvas = [Drawing.Bitmap]::new(1024,1024,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [Drawing.Graphics]::FromImage($canvas)
$g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
$g.DrawImageUnscaled($original,0,0)
$g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceOver
$g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
$path = [Drawing.Drawing2D.GraphicsPath]::new()
$path.AddString('KHO IPA',[Drawing.FontFamily]::new('Arial'),[int][Drawing.FontStyle]::Bold,112,[Drawing.PointF]::new(0,0),[Drawing.StringFormat]::GenericTypographic)
$b = $path.GetBounds()
$matrix = [Drawing.Drawing2D.Matrix]::new()
$matrix.Translate(-$b.X,-$b.Y,[Drawing.Drawing2D.MatrixOrder]::Append)
$matrix.Scale([single](565/$b.Width),[single](80/$b.Height),[Drawing.Drawing2D.MatrixOrder]::Append)
$matrix.Translate([single]((1024-565)/2),[single]823,[Drawing.Drawing2D.MatrixOrder]::Append)
$path.Transform($matrix)
$g.FillPath([Drawing.Brushes]::White,$path)
$canvas.Save($output,[Drawing.Imaging.ImageFormat]::Png)
$matrix.Dispose();$path.Dispose();$g.Dispose();$canvas.Dispose();$original.Dispose()
