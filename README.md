# ai-usage

El uso de tus suscripciones de ChatGPT (Codex) y Claude: cuánto te queda, cuándo se renueva cada cuota, qué resets gratis de Codex tienes y cuál conviene usar primero. Viene en dos formas: **Cuota**, una app para la barra de menú del Mac, y un dashboard web local.

## Cuota, la app de Mac

Requiere macOS 14 y las CLI de `codex` y `claude` con tu sesión iniciada. Para compilarla hace falta Xcode.

```bash
./mac/build-app.sh
open mac/build/Cuota.app
```

En la barra aparecen dos personajes, ChatGPT y Claude, llenos hasta la cuota que les queda. El que está despierto es el que conviene usar primero. En el panel, la barra es la cuota que queda y la marca es el tiempo que queda: si la barra pasa la marca, te sobra cuota.

**Avisos.** Cuota avisa cuando a un servicio le queda 20% y 5%, y cuando se renueva una cuota. Las sesiones de 5 horas solo avisan su renovación si iban en la mitad o menos.

**Resets gratis de Claude.** La CLI no los informa, así que Cuota usa la sesión que Claude Code guarda en el llavero para consultar un endpoint interno de Anthropic. Se identifica como Cuota, no guarda la sesión y solo consulta al abrir el panel, máximo cada 12 horas, o al apretar "Actualizar". macOS pide permiso antes; si lo rechazas, la función se apaga. También se apaga desde el menú "…". Los términos de Anthropic restringen que otras apps usen credenciales de Claude.ai, así que conviene revisarlo antes de repartir la app con esto prendido.

La firma del script solo sirve en el Mac donde se compiló. Para repartirla hay que firmarla con un certificado Developer ID y notarizarla.

Está inspirada en [CodexBar](https://github.com/steipete/CodexBar), de Peter Steinberger, pero no usa su código. Los tests corren con `swift test` dentro de `mac`.

## Dashboard: requisitos

- macOS o Linux, con Node 20 o superior.
- Las CLI con tu sesión iniciada: `codex login` y `claude`. Si te falta una, la otra se muestra igual.

## Dashboard: uso

Desde la carpeta del repo:

```bash
node bin/ai-usage.js
```

Abre `http://localhost:4141`, o un puerto libre si ese está ocupado.

## Integrarlo en otra cosa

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

Todo corre en tu computador y nadie más ve tu uso. El uso sale de cada CLI, sin leer ni guardar tokens. La única excepción son los resets gratis de Claude en Cuota, descritos arriba.

- **ChatGPT:** `codex app-server`, método `account/rateLimits/read`. Es la cuota de Codex, no la de los mensajes del chat.
- **Claude:** `claude -p "/usage"`, que no gasta cuota. No informa resets gratis (`freeResets: null`), así que el dashboard enlaza a la página de uso.

Ambas salidas pueden cambiar cuando se actualizan las CLI. Si una deja de leerse, el dashboard muestra el error en su tarjeta.

## Dashboard: tests

```bash
npm test
```
