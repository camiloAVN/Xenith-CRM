// Uso: node deploy-voz.mjs [RAILWAY_CRED_ID]  (correr desde la raíz del repo)
import fs from 'fs'
const base = 'https://n8n-production-2b81f.up.railway.app/api/v1'
const key = fs.readFileSync('N8NTOKEN.txt', 'utf8').trim()
const railway = process.argv[2]
const ids = { __PG_ID__: 'KLQoUaKtzVtI9hU4', __SUB_ID__: 'NIPKvsHaslvT0sav', __GROQ_CRED_ID__: 'uFuyqST0Cb3Qonrj', __ELEVEN_CRED_ID__: 'gRzlEkNV8gA2Fyqx', __AGENTE_ID__: 'aGzxzwuigVCxXOtJ', __TAREAS_ID__: '38RZPspXGkX97H5K', __RAILWAY_CRED_ID__: railway || 'x' }
const load = (f, extra = {}) => { let t = fs.readFileSync(f, 'utf8'); for (const [k, v] of Object.entries({ ...ids, ...extra })) t = t.split(k).join(v); const w = JSON.parse(t); return { name: w.name, nodes: w.nodes, connections: w.connections, settings: w.settings } }
const api = async (m, p, b) => { const r = await fetch(base + p, { method: m, headers: { 'X-N8N-API-KEY': key, 'Content-Type': 'application/json' }, body: b ? JSON.stringify(b) : undefined }); const j = await r.text(); if (!r.ok) throw new Error(`${m} ${p} ${r.status} ${j.slice(0, 400)}`); return JSON.parse(j || '{}') }
const lista = (await api('GET', '/workflows?limit=100')).data
const publicar = async (archivo, extra, ajustar) => {
  const body = load(archivo, extra); if (ajustar) ajustar(body)
  let w = lista.find(x => x.name === body.name)
  w = w ? await api('PUT', `/workflows/${w.id}`, body) : await api('POST', '/workflows', body)
  await api('POST', `/workflows/${w.id}/activate`, {})
  console.log(body.name, w.id); return w.id
}
const voz = await publicar('agente/n8n/voz.json')
const consumo = await publicar('agente/n8n/consumo.json', {}, b => {
  // Sin credencial de Railway el nodo queda apagado: deja pasar el dato y el reporte dice "sin datos".
  if (!railway) { const n = b.nodes.find(x => x.name === 'Railway'); n.disabled = true; delete n.credentials }
})
await publicar('agente/n8n/ejecutar-acciones.json', { __VOZ_ID__: voz, __CONSUMO_ID__: consumo })
