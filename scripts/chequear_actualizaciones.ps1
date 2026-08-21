# chequear_actualizaciones.ps1
#
# Revisa si hay una version nueva de la imagen de n8n en Docker Hub, comparado con la
# que tienes corriendo localmente. Si hay una diferencia, te avisa por tu propio bot
# de Telegram (el mismo que usa tu asistente).
#
# CONFIGURACION REQUERIDA (completar antes de usar, NO subir este archivo con tus
# valores reales rellenados - dejalo con placeholders en git y pon tus valores solo
# en tu copia local, o mejor aun, leelos desde variables de entorno):
$TELEGRAM_BOT_TOKEN = "PEGA_AQUI_TU_TOKEN_DEL_BOT"
$TELEGRAM_CHAT_ID   = "PEGA_AQUI_TU_CHAT_ID"
$NOMBRE_CONTENEDOR  = "n8n"

function Enviar-Telegram($mensaje) {
    $url = "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/sendMessage"
    $body = @{
        chat_id = $TELEGRAM_CHAT_ID
        text    = $mensaje
    }
    try {
        Invoke-RestMethod -Uri $url -Method Post -Body $body | Out-Null
    } catch {
        Write-Host "No se pudo enviar el mensaje a Telegram: $_"
    }
}

Write-Host "Revisando actualizaciones..."

# 1. Digest de la imagen local que esta corriendo
$digestLocal = docker inspect --format='{{index .Image}}' $NOMBRE_CONTENEDOR 2>$null
if (-not $digestLocal) {
    Enviar-Telegram "No pude revisar actualizaciones de n8n: el contenedor '$NOMBRE_CONTENEDOR' no esta corriendo. Revisa Docker Desktop."
    exit
}

# 2. Descargar la ultima version disponible sin reemplazar la que corre (dry-check)
docker pull docker.n8n.io/n8nio/n8n:latest | Out-Null
$digestRemoto = docker inspect --format='{{index .Id}}' docker.n8n.io/n8nio/n8n:latest 2>$null

# 3. Comparar
if ($digestLocal -ne $digestRemoto) {
    $mensaje = "Hay una actualizacion nueva de n8n disponible.`n`nPara actualizar (tus datos NO se pierden, quedan en el volumen n8n_data):`n`ndocker stop n8n`ndocker rm n8n`ndocker run -d --name n8n -p 5678:5678 -v n8n_data:/home/node/.n8n docker.n8n.io/n8nio/n8n"
    Enviar-Telegram $mensaje
    Write-Host "Actualizacion disponible - se envio aviso por Telegram."
} else {
    Write-Host "n8n esta al dia, no se envio ningun aviso."
}
