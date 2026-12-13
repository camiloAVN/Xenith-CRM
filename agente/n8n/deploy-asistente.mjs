// Publica el asistente personal: "Reto · Agenda", "Reto · Correo" y el router.
// Uso (desde la raíz del repo): node agente/n8n/deploy-asistente.mjs
// Busca solas las credenciales por tipo: googleCalendarOAuth2Api e imap.
// Sin credencial de Google, los nodos de Google quedan apagados (el resumen
// sale sin agenda). Sin credencial IMAP, "Reto · Correo" se crea pero inactivo.
import fs from 'fs'
const base = 'https://n8n-production-2b81f.up.railway.app/api/v1'
const key = fs.readFileSync('N8NTOKEN.txt', 'utf8').trim()
const api = async (m, p, b) => { const r = await fetch(base + p, { method: m, headers: { 'X-N8N-API-KEY': key, 'Content-Type': 'application/json' }, body: b ? JSON.stringify(b) : undefined }); const j = await r.text(); if (!r.ok) throw new Error(`${m} ${p} ${r.status} ${j.slice(0, 400)}`); return JSON.parse(j || '{}') }

const creds = (await api('GET', '/credentials?limit=100')).data ?? []
const gcal = creds.find(c => c.type === 'googleCalendarOAuth2Api')
const imap = creds.find(c => c.type === 'imap')

const ids = {
  __PG_ID__: 'KLQoUaKtzVtI9hU4', __SUB_ID__: 'NIPKvsHaslvT0sav', __AGENTE_ID__: 'aGzxzwuigVCxXOtJ', __TAREAS_ID__: '38RZPspXGkX97H5K',
  __VOZ_ID__: 'gu5I6Qwp5gzjz2eN', __CONSUMO_ID__: 'YgYduOhUKmNmlLpy',
  __GCAL_CRED_ID__: gcal?.id ?? 'x', __IMAP_CRED_ID__: imap?.id ?? 'x',
}
const load = (f, extra = {}) => { let t = fs.readFileSync(f, 'utf8'); for (const [k, v] of Object.entries({ ...ids, ...extra })) t = t.split(k).join(v); const w = JSON.parse(t); return { name: w.name, nodes: w.nodes, connections: w.connections, settings: w.settings } }
const lista = (await api('GET', '/workflows?limit=100')).data
const publicar = async (archivo, { extra, ajustar, activar = true } = {}) => {
  const body = load(archivo, extra); if (ajustar) ajustar(body)
  let w = lista.find(x => x.name === body.name)
  w = w ? await api('PUT', `/workflows/${w.id}`, body) : await api('POST', '/workflows', body)
  if (activar) await api('POST', `/workflows/${w.id}/activate`, {})
  else if (w.active) await api('POST', `/workflows/${w.id}/deactivate`, {})
  console.log(body.name, w.id, activar ? 'activo' : 'INACTIVO'); return w.id
}

const agenda = await publicar('agente/n8n/agenda.json', {
  ajustar: b => {
    if (gcal) { for (const n of b.nodes) if (n.credentials?.googleCalendarOAuth2Api) n.credentials.googleCalendarOAuth2Api.name = gcal.name; return }
    for (const n of b.nodes) if (n.credentials?.googleCalendarOAuth2Api) { n.disabled = true; delete n.credentials }
  },
})
await publicar('agente/n8n/correo.json', {
  activar: !!imap,
  ajustar: b => {
    const n = b.nodes.find(x => x.type === 'n8n-nodes-base.emailReadImap')
    if (imap) n.credentials.imap.name = imap.name; else delete n.credentials
  },
})
await publicar('agente/n8n/ejecutar-acciones.json', { extra: { __AGENDA_ID__: agenda } })
console.log('Google Calendar:', gcal ? `${gcal.name} (${gcal.id})` : 'sin credencial', '· IMAP:', imap ? `${imap.name} (${imap.id})` : 'sin credencial')
