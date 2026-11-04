// Cálculo de cotizaciones. Puro (sin Prisma ni React) para que el formulario,
// la API, la vista de detalle y el PDF den exactamente el mismo número.
//
//   por unidad = valor día inicial + días extra × valor día extra
//   subtotal   = cantidad × por unidad
//   total ítem = subtotal − descuento % (si el ítem tiene descuento)
//
//   subtotal cotización = Σ total ítem
//   base IVA            = subtotal − descuento general (pesos)
//   total               = base + IVA %

export interface ItemPricingInput {
  quantity: number
  unitPrice: number
  extraDays?: number
  extraDayPrice?: number
  hasDiscount?: boolean
  discountPercent?: number
}

export interface ItemAmounts {
  perUnit: number
  subtotal: number
  discountPercent: number
  discountAmount: number
  total: number
}

export const DEFAULT_TAX_RATE = 19

export const CATEGORY_SUGGESTIONS = [
  'Producción',
  'Personal',
  'Equipos',
  'Logística',
  'Transporte',
  'Desarrollo',
]

const num = (v: unknown) => {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}

export const round2 = (n: number) => Math.round(n * 100) / 100

export function itemAmounts(item: ItemPricingInput): ItemAmounts {
  const quantity = Math.max(0, num(item.quantity))
  const extraDays = Math.max(0, num(item.extraDays))
  const perUnit = num(item.unitPrice) + extraDays * num(item.extraDayPrice)
  const subtotal = round2(quantity * perUnit)
  const discountPercent = item.hasDiscount
    ? Math.min(100, Math.max(0, num(item.discountPercent)))
    : 0
  const discountAmount = round2((subtotal * discountPercent) / 100)
  return {
    perUnit: round2(perUnit),
    subtotal,
    discountPercent,
    discountAmount,
    total: round2(subtotal - discountAmount),
  }
}

export function quotationTotals(
  itemTotals: number[],
  discount: number,
  taxRate: number
) {
  const subtotal = round2(itemTotals.reduce((a, b) => a + num(b), 0))
  const generalDiscount = Math.max(0, num(discount))
  const taxable = round2(subtotal - generalDiscount)
  const tax = round2((taxable * num(taxRate)) / 100)
  return { subtotal, discount: generalDiscount, taxable, tax, total: round2(taxable + tax) }
}

/**
 * Agrupa ítems por categoría respetando el orden de aparición (los ítems ya
 * vienen ordenados por `order`). `name` nulo = ítems sin categoría.
 */
export function groupByCategory<T extends { category?: string | null }>(items: T[]) {
  const groups: { name: string | null; items: T[] }[] = []
  for (const item of items) {
    const name = item.category?.trim() || null
    let group = groups.find((g) => g.name === name)
    if (!group) {
      group = { name, items: [] }
      groups.push(group)
    }
    group.items.push(item)
  }
  return groups
}

const copFormatter = new Intl.NumberFormat('es-CO', {
  style: 'currency',
  currency: 'COP',
  minimumFractionDigits: 0,
  maximumFractionDigits: 0,
})

export function formatCOP(amount: unknown): string {
  return copFormatter.format(num(amount))
}

export function formatPercent(value: unknown): string {
  const n = num(value)
  return `${Number.isInteger(n) ? n : n.toFixed(2).replace(/\.?0+$/, '')} %`
}
