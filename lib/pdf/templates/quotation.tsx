import React from 'react'
import fs from 'fs'
import path from 'path'
import {
  Document,
  Page,
  Text,
  View,
  Image,
  StyleSheet,
  Font,
  Svg,
  Defs,
  LinearGradient,
  Stop,
  Rect,
} from '@react-pdf/renderer'
import { formatCOP, formatPercent, groupByCategory } from '@/lib/quotation/calc'
import { formatDueDate } from '@/lib/utils/due-date'

// Fuentes y logo viven en lib/pdf/assets. next.config.ts los incluye en el
// bundle de la ruta del PDF (outputFileTracingIncludes); sin eso Vercel no los sube.
const ASSETS = path.join(process.cwd(), 'lib', 'pdf', 'assets')
const asset = (file: string) => path.join(ASSETS, file)
// Como ruta, react-pdf intenta descargar la imagen con fetch; como buffer, no.
const LOGO = { data: fs.readFileSync(asset('logo.png')), format: 'png' as const }

Font.register({
  family: 'Chakra Petch',
  fonts: [
    { src: asset('chakra-petch-latin-600-normal.woff'), fontWeight: 600 },
    { src: asset('chakra-petch-latin-700-normal.woff'), fontWeight: 700 },
  ],
})
Font.register({
  family: 'Manrope',
  fonts: [
    { src: asset('manrope-latin-400-normal.woff'), fontWeight: 400 },
    { src: asset('manrope-latin-600-normal.woff'), fontWeight: 600 },
    { src: asset('manrope-latin-700-normal.woff'), fontWeight: 700 },
  ],
})
Font.register({
  family: 'JetBrains Mono',
  src: asset('jetbrains-mono-latin-500-normal.woff'),
  fontWeight: 500,
})
// Sin esto react-pdf parte palabras con guiones a mitad de línea.
Font.registerHyphenationCallback((word) => [word])

export const COMPANY = {
  name: 'XENITH',
  tagline: 'Ingeniería robótica · Desarrollo de software',
  nit: '901959587-6',
  phone: '313 886 3565',
  email: 'camilo.vargas@xenith.com.co',
  web: 'www.xenith.com.co',
}

// Paleta del sitio público (app/(public)/site.css).
const C = {
  ink: '#05070e',
  blue: '#2f80ff',
  blueSoft: '#5aa0ff',
  cyan: '#3fe0ff',
  text: '#111827',
  muted: '#6b7280',
  line: '#e3e8f2',
  tint: '#f3f7ff',
  white: '#ffffff',
}

const PAD = 40

const s = StyleSheet.create({
  page: {
    paddingTop: PAD,
    paddingBottom: 56,
    paddingHorizontal: PAD,
    fontFamily: 'Manrope',
    fontSize: 9,
    color: C.text,
    backgroundColor: C.white,
  },
  mono: { fontFamily: 'JetBrains Mono', fontWeight: 500 },

  // ── Encabezado oscuro ──
  header: {
    marginTop: -PAD,
    marginHorizontal: -PAD,
    backgroundColor: C.ink,
    paddingHorizontal: PAD,
    paddingTop: 26,
    paddingBottom: 18,
  },
  headerTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  logo: { width: 270, height: 41 },
  tagline: {
    marginTop: 10,
    fontSize: 7.5,
    letterSpacing: 1.2,
    color: C.blueSoft,
    textTransform: 'uppercase',
  },
  docBox: { alignItems: 'flex-end' },
  docLabel: { fontSize: 7.5, letterSpacing: 2, color: C.cyan },
  docNumber: {
    fontFamily: 'Chakra Petch',
    fontWeight: 700,
    fontSize: 20,
    color: C.white,
    marginTop: 3,
  },
  docMetaRow: { flexDirection: 'row', marginTop: 4 },
  docMetaLabel: { fontSize: 7.5, color: '#8a94a8', width: 62, textAlign: 'right', marginRight: 6 },
  docMetaValue: { fontSize: 8.5, color: C.white, fontWeight: 600 },

  companyStrip: {
    flexDirection: 'row',
    marginTop: 16,
    borderTop: '0.75 solid #1c2640',
    paddingTop: 10,
  },
  companyCell: { flex: 1 },
  companyCellWide: { flex: 1.5 },
  companyLabel: { fontSize: 6.5, letterSpacing: 1.4, color: '#7d8aa5', marginBottom: 3 },
  companyValue: { fontSize: 8.5, color: C.white, fontWeight: 600 },
  accentBar: { marginHorizontal: -PAD, marginBottom: 18 },

  // ── Cliente y proyecto ──
  infoRow: { flexDirection: 'row', marginBottom: 16 },
  infoCard: {
    flex: 1,
    backgroundColor: C.tint,
    borderLeft: `2.5 solid ${C.blue}`,
    paddingVertical: 10,
    paddingHorizontal: 14,
  },
  infoGap: { width: 14 },
  eyebrow: { fontSize: 6.5, letterSpacing: 1.6, color: C.blue, marginBottom: 6 },
  infoTitle: {
    fontFamily: 'Chakra Petch',
    fontWeight: 700,
    fontSize: 12,
    color: C.ink,
    marginBottom: 4,
  },
  infoText: { fontSize: 8.5, color: '#374151', lineHeight: 1.5 },

  // ── Cuadros por categoría ──
  table: { marginBottom: 10 },
  catHead: {
    flexDirection: 'row',
    alignItems: 'center',
    borderBottom: `1.5 solid ${C.ink}`,
    paddingBottom: 5,
    marginBottom: 2,
  },
  catIndex: { fontSize: 8, color: C.blue, marginRight: 8 },
  catName: {
    fontFamily: 'Chakra Petch',
    fontWeight: 700,
    fontSize: 12,
    color: C.ink,
    textTransform: 'uppercase',
    letterSpacing: 0.8,
  },
  thead: {
    flexDirection: 'row',
    paddingVertical: 6,
    paddingHorizontal: 6,
    borderBottom: `0.75 solid ${C.line}`,
  },
  th: { fontSize: 6.5, letterSpacing: 1.1, color: C.muted },
  row: {
    flexDirection: 'row',
    paddingVertical: 5.5,
    paddingHorizontal: 6,
    borderBottom: `0.75 solid ${C.line}`,
    alignItems: 'flex-start',
  },
  rowAlt: { backgroundColor: '#fafbfe' },
  colNum: { width: 20 },
  colDesc: { flex: 1, paddingRight: 8 },
  colNarrow: { width: 40, textAlign: 'right' },
  colMoney: { width: 76, textAlign: 'right' },
  colExtra: { width: 90, textAlign: 'right' },
  cellNum: { fontSize: 7.5, color: C.muted },
  cellDesc: { fontSize: 9, fontWeight: 600, color: C.text },
  cellDetail: { fontSize: 7, color: C.muted, marginTop: 2 },
  cell: { fontSize: 8.5 },
  cellTotal: { fontSize: 9, fontWeight: 700, color: C.ink },
  catTotal: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    marginTop: 5,
  },
  catTotalBox: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: C.tint,
    borderRight: `2.5 solid ${C.blue}`,
    paddingVertical: 6,
    paddingHorizontal: 10,
  },
  catTotalLabel: { fontSize: 6.5, letterSpacing: 1.2, color: C.blue, marginRight: 14 },
  catTotalValue: { fontFamily: 'Chakra Petch', fontWeight: 700, fontSize: 11, color: C.ink },

  // ── Totales ──
  totalsWrap: { flexDirection: 'row', alignItems: 'flex-start', marginTop: 4 },
  totals: { width: 250, backgroundColor: C.ink, paddingVertical: 11, paddingHorizontal: 16 },
  totalsLine: { flexDirection: 'row', justifyContent: 'space-between', marginBottom: 4 },
  totalsLabel: { fontSize: 8.5, color: '#c9d2e3' },
  totalsValue: { fontSize: 8.5, color: C.white, fontWeight: 600 },
  grandRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-end',
    marginTop: 4,
    paddingTop: 8,
    borderTop: `1 solid ${C.blue}`,
  },
  grandLabel: { fontSize: 7.5, letterSpacing: 2, color: C.cyan },
  grandValue: { fontFamily: 'Chakra Petch', fontWeight: 700, fontSize: 18, color: C.white },
  grandNote: { fontSize: 6.5, color: '#7d8aa5', marginTop: 4, textAlign: 'right' },

  // ── Notas ──
  notes: { flex: 1, paddingRight: 24, paddingTop: 4 },
  notesBlock: { marginBottom: 12 },
  notesText: { fontSize: 8.5, color: '#374151', lineHeight: 1.55 },

  // ── Pie ──
  footer: {
    position: 'absolute',
    bottom: 22,
    left: PAD,
    right: PAD,
    flexDirection: 'row',
    justifyContent: 'space-between',
    borderTop: `0.75 solid ${C.line}`,
    paddingTop: 8,
  },
  footerText: { fontSize: 7, color: C.muted },
})

type Money = number | string | { toString(): string }

interface PdfItem {
  id: string
  description: string
  category: string | null
  quantity: number
  unitPrice: Money
  extraDays: number
  extraDayPrice: Money
  discountPercent: Money
  subtotal: Money
  total: Money
}

export interface QuotationPDFData {
  quotationNumber: string
  title: string
  description?: string | null
  createdAt: Date | string
  validUntil: Date | string
  subtotal: Money
  discount: Money
  tax: Money
  taxRate?: Money | null
  total: Money
  notes?: string | null
  terms?: string | null
  client: {
    name: string
    company?: string | null
    email: string
    phone?: string | null
    address?: string | null
    city?: string | null
    country?: string | null
    taxId?: string | null
  }
  items: PdfItem[]
}

const LONG_DATE: Intl.DateTimeFormatOptions = { day: 'numeric', month: 'long', year: 'numeric' }

/** Un instante real (createdAt) mostrado en hora de Bogotá, no en la del servidor. */
function formatInstant(value: Date | string) {
  return new Intl.DateTimeFormat('es-CO', { ...LONG_DATE, timeZone: 'America/Bogota' }).format(
    new Date(value)
  )
}

function AccentBar() {
  // 595pt = ancho de A4.
  return (
    <Svg width={595} height={4} style={s.accentBar}>
      <Defs>
        <LinearGradient id="xenith-accent" x1="0" y1="0" x2="1" y2="0">
          <Stop offset="0" stopColor={C.blue} />
          <Stop offset="0.6" stopColor={C.blueSoft} />
          <Stop offset="1" stopColor={C.cyan} />
        </LinearGradient>
      </Defs>
      <Rect x={0} y={0} width={595} height={4} fill="url(#xenith-accent)" />
    </Svg>
  )
}

export function QuotationPDFDocument({ quotation }: { quotation: QuotationPDFData }) {
  const items = quotation.items ?? []
  const groups = groupByCategory(items)
  const showExtraDays = items.some((i) => Number(i.extraDays) > 0)
  const showDiscount = items.some((i) => Number(i.discountPercent) > 0)
  // Con una sola categoría sin nombre no hace falta repetir su total: es el subtotal.
  const showCategoryTotals = groups.length > 1 || groups[0]?.name != null
  const taxRate = Number(quotation.taxRate ?? 19)
  const groupTotal = (group: { items: PdfItem[] }) =>
    group.items.reduce((acc, i) => acc + Number(i.total), 0)
  const client = quotation.client
  const clientLines = [
    client.company,
    client.taxId && `NIT ${client.taxId}`,
    client.email,
    client.phone,
    client.address,
    [client.city, client.country].filter(Boolean).join(', '),
  ].filter(Boolean)
  // Numeración corrida a través de todas las categorías.
  const rowNumbers = new Map(items.map((item, i) => [item.id, i + 1]))

  return (
    <Document
      title={`Cotización ${quotation.quotationNumber}`}
      author={COMPANY.name}
      subject={quotation.title}
    >
      <Page size="A4" style={s.page}>
        {/* Encabezado */}
        <View style={s.header}>
          <View style={s.headerTop}>
            <View>
              {/* eslint-disable-next-line jsx-a11y/alt-text -- Image de react-pdf, no de HTML */}
              <Image src={LOGO} style={s.logo} />
              <Text style={[s.mono, s.tagline]}>{COMPANY.tagline}</Text>
            </View>
            <View style={s.docBox}>
              <Text style={[s.mono, s.docLabel]}>COTIZACIÓN</Text>
              <Text style={s.docNumber}>{quotation.quotationNumber}</Text>
              <View style={[s.docMetaRow, { marginTop: 8 }]}>
                <Text style={s.docMetaLabel}>Fecha</Text>
                <Text style={s.docMetaValue}>{formatInstant(quotation.createdAt)}</Text>
              </View>
              <View style={s.docMetaRow}>
                <Text style={s.docMetaLabel}>Válida hasta</Text>
                <Text style={s.docMetaValue}>{formatDueDate(quotation.validUntil, LONG_DATE)}</Text>
              </View>
            </View>
          </View>

          <View style={s.companyStrip}>
            <View style={s.companyCell}>
              <Text style={[s.mono, s.companyLabel]}>NIT</Text>
              <Text style={s.companyValue}>{COMPANY.nit}</Text>
            </View>
            <View style={s.companyCell}>
              <Text style={[s.mono, s.companyLabel]}>TELÉFONO</Text>
              <Text style={s.companyValue}>{COMPANY.phone}</Text>
            </View>
            <View style={s.companyCellWide}>
              <Text style={[s.mono, s.companyLabel]}>CORREO</Text>
              <Text style={s.companyValue}>{COMPANY.email}</Text>
            </View>
            <View style={s.companyCell}>
              <Text style={[s.mono, s.companyLabel]}>SITIO WEB</Text>
              <Text style={s.companyValue}>{COMPANY.web}</Text>
            </View>
          </View>
        </View>
        <AccentBar />

        {/* Cliente y proyecto */}
        <View style={s.infoRow} wrap={false}>
          <View style={s.infoCard}>
            <Text style={[s.mono, s.eyebrow]}>CLIENTE</Text>
            <Text style={s.infoTitle}>{client.name}</Text>
            {clientLines.map((line, i) => (
              <Text key={i} style={s.infoText}>
                {line}
              </Text>
            ))}
          </View>
          <View style={s.infoGap} />
          <View style={s.infoCard}>
            <Text style={[s.mono, s.eyebrow]}>PROYECTO</Text>
            <Text style={s.infoTitle}>{quotation.title}</Text>
            {quotation.description && <Text style={s.infoText}>{quotation.description}</Text>}
          </View>
        </View>

        {/* Un cuadro por categoría */}
        {groups.map((group, groupIndex) => (
          <View key={group.name ?? `sin-categoria-${groupIndex}`} style={s.table}>
            <View wrap={false}>
              <View style={s.catHead}>
                <Text style={[s.mono, s.catIndex]}>
                  {String(groupIndex + 1).padStart(2, '0')}
                </Text>
                <Text style={s.catName}>{group.name ?? 'Conceptos'}</Text>
              </View>
              <View style={s.thead}>
                <Text style={[s.mono, s.th, s.colNum]}>#</Text>
                <Text style={[s.mono, s.th, s.colDesc]}>DESCRIPCIÓN</Text>
                <Text style={[s.mono, s.th, s.colNarrow]}>CANT.</Text>
                <Text style={[s.mono, s.th, s.colMoney]}>
                  {showExtraDays ? 'VALOR DÍA' : 'VALOR UNIT.'}
                </Text>
                {showExtraDays && <Text style={[s.mono, s.th, s.colExtra]}>DÍAS EXTRA</Text>}
                {showDiscount && <Text style={[s.mono, s.th, s.colNarrow]}>DESC.</Text>}
                <Text style={[s.mono, s.th, s.colMoney]}>TOTAL</Text>
              </View>
            </View>

            {group.items.map((item, i) => {
              const extraDays = Number(item.extraDays) || 0
              const discountPercent = Number(item.discountPercent) || 0
              return (
                <View
                  key={item.id}
                  style={i % 2 === 1 ? [s.row, s.rowAlt] : s.row}
                  wrap={false}
                >
                  <Text style={[s.mono, s.cellNum, s.colNum]}>
                    {String(rowNumbers.get(item.id) ?? 0).padStart(2, '0')}
                  </Text>
                  <View style={s.colDesc}>
                    <Text style={s.cellDesc}>{item.description}</Text>
                    {discountPercent > 0 && (
                      <Text style={s.cellDetail}>
                        Subtotal {formatCOP(item.subtotal)} · descuento {formatPercent(discountPercent)}
                      </Text>
                    )}
                  </View>
                  <Text style={[s.cell, s.colNarrow]}>{item.quantity}</Text>
                  <Text style={[s.cell, s.colMoney]}>{formatCOP(item.unitPrice)}</Text>
                  {showExtraDays && (
                    <Text style={[s.cell, s.colExtra]}>
                      {extraDays > 0 ? `${extraDays} × ${formatCOP(item.extraDayPrice)}` : '—'}
                    </Text>
                  )}
                  {showDiscount && (
                    <Text style={[s.cell, s.colNarrow]}>
                      {discountPercent > 0 ? formatPercent(discountPercent) : '—'}
                    </Text>
                  )}
                  <Text style={[s.cellTotal, s.colMoney]}>{formatCOP(item.total)}</Text>
                </View>
              )
            })}

            {showCategoryTotals && (
              <View style={s.catTotal} wrap={false}>
                <View style={s.catTotalBox}>
                  <Text style={[s.mono, s.catTotalLabel]}>
                    TOTAL {(group.name ?? 'conceptos').toUpperCase()}
                  </Text>
                  <Text style={s.catTotalValue}>{formatCOP(groupTotal(group))}</Text>
                </View>
              </View>
            )}
          </View>
        ))}

        {/* Notas a la izquierda, totales a la derecha */}
        <View style={s.totalsWrap} wrap={false}>
          <View style={s.notes}>
            {quotation.notes && (
              <View style={s.notesBlock}>
                <Text style={[s.mono, s.eyebrow]}>NOTAS</Text>
                <Text style={s.notesText}>{quotation.notes}</Text>
              </View>
            )}
            {quotation.terms && (
              <View style={s.notesBlock}>
                <Text style={[s.mono, s.eyebrow]}>TÉRMINOS Y CONDICIONES</Text>
                <Text style={s.notesText}>{quotation.terms}</Text>
              </View>
            )}
          </View>
          <View style={s.totals}>
            <View style={s.totalsLine}>
              <Text style={s.totalsLabel}>Subtotal</Text>
              <Text style={s.totalsValue}>{formatCOP(quotation.subtotal)}</Text>
            </View>
            {Number(quotation.discount) > 0 && (
              <View style={s.totalsLine}>
                <Text style={s.totalsLabel}>Descuento</Text>
                <Text style={s.totalsValue}>-{formatCOP(quotation.discount)}</Text>
              </View>
            )}
            <View style={s.totalsLine}>
              <Text style={s.totalsLabel}>IVA ({formatPercent(taxRate)})</Text>
              <Text style={s.totalsValue}>{formatCOP(quotation.tax)}</Text>
            </View>
            <View style={s.grandRow}>
              <Text style={[s.mono, s.grandLabel]}>TOTAL</Text>
              <Text style={s.grandValue}>{formatCOP(quotation.total)}</Text>
            </View>
            <Text style={s.grandNote}>Valores en pesos colombianos (COP)</Text>
          </View>
        </View>

        {/* Pie */}
        <View style={s.footer} fixed>
          <Text style={s.footerText}>
            {COMPANY.name} · NIT {COMPANY.nit} · {COMPANY.web} · {COMPANY.phone}
          </Text>
          <Text
            style={[s.mono, s.footerText]}
            render={({ pageNumber, totalPages }) =>
              `${quotation.quotationNumber} · ${pageNumber}/${totalPages}`
            }
          />
        </View>
      </Page>
    </Document>
  )
}
