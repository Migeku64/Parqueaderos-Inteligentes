# Mide el tiempo de respuesta de la API (RNF 03).
# Uso: powershell -File backend/scripts/medir_respuesta.ps1 [-Url https://...] [-Veces 20]
param(
  [string]$Url = "https://parqueadero-api-ynr1.onrender.com/health",
  [int]$Veces = 20
)

Write-Host "Despertando el servidor..."
Invoke-WebRequest $Url -UseBasicParsing | Out-Null

$tiempos = 1..$Veces | ForEach-Object {
  (Measure-Command { Invoke-WebRequest $Url -UseBasicParsing | Out-Null }).TotalMilliseconds
}

$prom = ($tiempos | Measure-Object -Average).Average
$max = ($tiempos | Measure-Object -Maximum).Maximum
$min = ($tiempos | Measure-Object -Minimum).Minimum
"{0} consultas a {1}" -f $Veces, $Url
"Promedio: {0:N0} ms   Minimo: {1:N0} ms   Maximo: {2:N0} ms" -f $prom, $min, $max
