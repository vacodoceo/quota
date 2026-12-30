<div align="center">

<img src="docs/icon.png" width="96" alt="">

# Quota

[Instalar](#instalar) · [Personajes](#personajes) · [Cómo funciona](#cómo-funciona) · [Dashboard web](#dashboard-web)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.webp">
  <img src="docs/hero-light.webp" alt="Sabe cuánto te queda. Tu cuota de Claude y ChatGPT, en la barra de menú de tu Mac.">
</picture>

</div>

## Instalar

Abre la Terminal y pega esta línea, o pásasela a tu agente:

```bash
curl -fsSL https://github.com/vacodoceo/quota/raw/main/install.sh | sh
```

Descarga [la última versión](https://github.com/vacodoceo/quota/releases/latest), la deja en Aplicaciones y la abre. La primera vez te recibe una ventana para elegir tu estilo, conectar tus cuentas y activar las mascotas y los avisos. Después vive en la barra de menú.

**Necesitas** macOS 14 o superior y [Claude Code](https://github.com/anthropics/claude-code) o [Codex](https://github.com/openai/codex) con la sesión de tu suscripción iniciada. Si te falta algo, Quota te ayuda a instalarlo y a iniciar sesión. Les pregunta el uso, sin pedirte claves ni leer tokens.

<details>
<summary>Instalarla a mano o compilarla</summary>

1. Descarga `Quota.zip` desde [Releases](https://github.com/vacodoceo/quota/releases/latest), descomprímelo y mueve `Quota.app` a Aplicaciones.
2. Ábrela. macOS la va a bloquear, porque no está notarizada por Apple.
3. Ve a **Ajustes del Sistema → Privacidad y seguridad** y elige **Abrir igualmente**.

Para compilarla, con Xcode instalado:

```bash
./mac/build-app.sh --install
```

</details>

## Qué hace

- **Muestra lo que te queda.** Los personajes de la barra se llenan según tu cuota y cierran los ojos cuando se acaba.
- **Te dice cuál usar primero.** El panel marca la cuota que perderías si no la usas antes de que se renueve.
- **Te avisa.** Al 20%, al 0% y cuando se renueva. Cada aviso se apaga por separado.
- **Te acompaña.** Los personajes pueden flotar sobre tus apps como mascotas. Arrástralos adonde quieras.
- **Se adapta.** Si usas solo Claude o solo ChatGPT, muestra solo ese.
- **Se actualiza sola.**

## Personajes

Cada uno cambia toda la app: tipografía, íconos, colores y formas. Elige uno en **Más** (⌘K), o "Al azar" para tener uno distinto cada día.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/themes-dark.webp">
  <img src="docs/themes-light.webp" alt="Los cinco personajes: Mínimo, Garabato, Sticker, Mochi y Bitbots">
</picture>

## Cómo funciona

<details>
<summary><b>Qué significa cada cosa</b></summary>

<br>

Todos los porcentajes son lo que te queda. El "Límite de 5 horas" no es de un chat: es de toda la cuenta y parte con tu primer mensaje.

"Aprovecha" marca el servicio que conviene usar primero. No siempre es el que tiene más cuota, sino el que perdería más si no la usas antes de que se renueve. Si da casi lo mismo, no marca ninguno.

Los resets gratis solo aparecen para Codex. Anthropic informa los de Claude únicamente a sus propias apps.

</details>

<details>
<summary><b>Cada cuánto lee tu cuota</b></summary>

<br>

Cada 10 minutos. Si Claude responde que le preguntan muy seguido, Quota espera 20 minutos y mientras tanto muestra el último dato, con su hora.

</details>

<details>
<summary><b>Avisos</b></summary>

<br>

Se activan en la bienvenida o después, en **Más**. macOS te va a pedir permiso. Las sesiones de 5 horas solo avisan su renovación si iban en la mitad o menos.

</details>

<details>
<summary><b>Mascotas en la pantalla</b></summary>

<br>

Se prenden en el panel. Cerca de un borde se anclan. Al pasar el mouse muestran la cuota. Con un clic abren Claude o ChatGPT: la app de escritorio si la tienes, o la web. Los personajes del panel hacen lo mismo. Con clic derecho puedes ver el panel de cuota o esconderlas.

</details>

<details>
<summary><b>Solo Claude o solo ChatGPT</b></summary>

<br>

Quota muestra los servicios cuya CLI tengas instalada. Si tienes ambas y usas una, esconde la otra en **Más**, en la fila **Mostrar**: no la consulta ni te avisa de ella.

</details>

<details>
<summary><b>Inicio, teclado y versiones nuevas</b></summary>

<br>

Quota se abre sola al iniciar el Mac; eso se cambia en **Más** (⌘K). Ese menú se recorre con las flechas: Enter elige y Esc lo cierra.

Busca una versión nueva cada día en este repo y la instala cuando no estás mirando el panel. En **Más** puedes apagar eso con **Automática**, o apretar **Buscar** para revisar al tiro. Cada versión va firmada y Quota rechaza las que no calzan con esa firma. De eso se encarga [Sparkle](https://sparkle-project.org).

</details>

## Dashboard web

El repo también trae un dashboard local con los mismos datos, para macOS o Linux.

### Requisitos

- macOS o Linux, con Node 20 o superior.
- Las CLI con tu sesión iniciada: `codex login` y `claude`. Si te falta una, la otra se muestra igual.

### Uso

Desde la carpeta del repo:

```bash
node bin/ai-usage.js
```

Abre `http://localhost:4141`, o un puerto libre si ese está ocupado.

### Integrarlo en otra cosa

- `node bin/ai-usage.js --json` imprime todo en JSON, útil para una statusline, Raycast o un script.
- `GET http://localhost:4141/api/usage` entrega lo mismo mientras el dashboard está corriendo. Guarda el resultado 5 minutos; con `?refresh` lo vuelve a leer.

```json
{
  "fetchedAt": "2026-12-29T14:35:00.000Z",
  "suggestion": { "id": "claude", "remainingPercent": 72, "resetsAt": "2026-12-30T08:00:00.000Z" },
  "providers": [
    {
      "id": "claude",
      "name": "Claude",
      "url": "https://claude.ai/settings/usage",
      "limits": [
        {
          "label": "Semana",
          "general": true,
          "usedPercent": 28,
          "windowMinutes": 10080,
          "resetsAt": "2026-12-30T08:00:00.000Z"
        }
      ],
      "freeResets": null,
      "error": null
    }
  ]
}
```

## De dónde salen los datos

Todo corre en tu computador y nadie más ve tu uso. El uso sale de cada CLI, sin leer ni guardar tokens.

- **ChatGPT:** `codex app-server`, método `account/rateLimits/read`. Es la cuota de Codex, no la de los mensajes del chat.
- **Claude:** `claude -p "/usage"`, que no gasta cuota. No informa resets gratis (`freeResets: null`), así que el dashboard enlaza a la página de uso.

Ambas salidas pueden cambiar cuando se actualizan las CLI. Si una deja de leerse, el dashboard muestra el error en su tarjeta.

## Desarrollo

Los tests de la app corren con `swift test` dentro de `mac`, y los del dashboard con `npm test`.

Para publicar una versión, sube `VERSION` y `BUILD_NUMBER` en `mac/build-app.sh`, corre `./mac/build-app.sh --zip` y agrega `Quota.zip` y `appcast.xml` a un release `v<versión>`. Las apps instaladas se enteran por `appcast.xml`. La llave que firma está en el llavero de quien publica.

Quota no envía datos de uso. [Las métricas](https://github.com/vacodoceo/quota/tree/metrics) salen de los contadores de descargas de GitHub, que se leen una vez al día.

Está inspirada en [CodexBar](https://github.com/steipete/CodexBar), de Peter Steinberger, pero no usa su código.
