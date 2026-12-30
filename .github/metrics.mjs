// Adds today's GitHub download counts to the folder given, as data.csv and a README.md that reads them.
//   node .github/metrics.mjs <folder>
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const folder = process.argv[2];
const file = join(folder, 'data.csv');
const header = 'date,appcast,zip';

const releases = [];
for (let page = 1; ; page++) {
  const response = await fetch(`https://api.github.com/repos/vacodoceo/quota/releases?per_page=100&page=${page}`, {
    headers: process.env.GH_TOKEN ? { authorization: `Bearer ${process.env.GH_TOKEN}` } : {},
  });
  if (!response.ok) throw new Error(`GitHub answered ${response.status}`);
  const batch = await response.json();
  releases.push(...batch);
  if (batch.length < 100) break;
}

// All releases together, because each one starts its own count at zero.
const total = (name) =>
  releases.flatMap((release) => release.assets).reduce((sum, asset) => sum + (asset.name === name ? asset.download_count : 0), 0);

const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Santiago' }).format(new Date());
const rows = (existsSync(file) ? readFileSync(file, 'utf8').trim().split('\n').slice(1) : [])
  .map((line) => line.split(','))
  .filter(([date]) => date !== today)
  .map(([date, appcast, zip]) => ({ date, appcast: Number(appcast), zip: Number(zip) }));
rows.push({ date: today, appcast: total('appcast.xml'), zip: total('Quota.zip') });
writeFileSync(file, [header, ...rows.map((row) => `${row.date},${row.appcast},${row.zip}`)].join('\n') + '\n');

const days = rows
  .slice(1)
  .map((row, index) => ({ date: row.date, checks: row.appcast - rows[index].appcast, downloads: row.zip - rows[index].zip }))
  .slice(-30);
const chart = `\`\`\`mermaid
xychart-beta
  title "Quotas en uso por día, aproximado"
  x-axis [${days.map((day) => `"${day.date.slice(8)}/${day.date.slice(5, 7)}"`).join(', ')}]
  y-axis "Consultas" 0 --> ${Math.max(5, ...days.map((day) => day.checks))}
  bar [${days.map((day) => day.checks).join(', ')}]
\`\`\``;
const table = ['| Día | En uso (aprox.) | Descargas |', '| --- | ---: | ---: |', ...days.toReversed().map((day) => `| ${day.date} | ${day.checks} | ${day.downloads} |`)].join('\n');

writeFileSync(
  join(folder, 'README.md'),
  `# Uso de Quota

${days.length ? `${chart}\n\n${table}` : 'La primera lectura ya está guardada. Los números por día aparecen desde la segunda.'}

Cada fila cuenta lo que pasó desde la lectura anterior. Se lee una vez al día, en la mañana de Chile.

- **En uso:** cada Quota con actualizaciones automáticas consulta una vez al día si hay una versión nueva, y GitHub cuenta esas consultas. Es una estimación: apretar **Buscar** suma otra, y un Mac apagado o con las actualizaciones apagadas no suma.
- **Descargas:** instalaciones nuevas y actualizaciones, juntas. Suben cuando sale una versión.

En total, Quota se ha descargado ${rows.at(-1).zip} veces.

Quota no envía datos de uso. Estos números son los contadores públicos de descargas de GitHub.
`,
);
