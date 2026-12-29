# ai-usage

Dashboard local con el uso de tus suscripciones de ChatGPT (Codex) y Claude: cuánto llevas, cuándo se renueva cada cuota, qué resets gratis de Codex tienes y cuál conviene usar primero.

## Requisitos

- macOS o Linux, con Node 20 o superior.
- Las CLI con tu sesión iniciada: `codex login` y `claude`. Si te falta una, la otra se muestra igual.

## Uso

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

Todo corre en tu computador y nadie más ve tu uso. La app no lee ni guarda tokens: le pregunta a cada CLI.

- **ChatGPT:** `codex app-server`, método `account/rateLimits/read`. Es la cuota de Codex, no la de los mensajes del chat.
- **Claude:** `claude -p "/usage"`, que no gasta cuota. No informa resets gratis (`freeResets: null`), así que el dashboard enlaza a la página de uso.

Ambas salidas pueden cambiar cuando se actualizan las CLI. Si una deja de leerse, el dashboard muestra el error en su tarjeta.

## Tests

```bash
npm test
```
