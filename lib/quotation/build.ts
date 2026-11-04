import { Decimal } from '@prisma/client/runtime/library'
import type { QuotationFormData } from '@/lib/validations/quotation'
import { DEFAULT_TAX_RATE, itemAmounts, quotationTotals } from './calc'

/**
 * Convierte el formulario validado en filas para Prisma.
 * Los ítems se ordenan por categoría (en el orden de las categorías) y,
 * dentro de cada una, en el orden del formulario: así `order` basta para
 * reconstruir los cuadros del PDF.
 */
export function buildQuotationData(data: QuotationFormData) {
  const items: {
    description: string
    category: string | null
    quantity: number
    unitPrice: Decimal
    extraDays: number
    extraDayPrice: Decimal
    discountPercent: Decimal
    subtotal: Decimal
    total: Decimal
    order: number
  }[] = []

  for (const category of data.categories) {
    const name = category.name.trim() || null
    for (const item of data.items.filter((i) => i.categoryKey === category.key)) {
      const amounts = itemAmounts(item)
      items.push({
        description: item.description.trim(),
        category: name,
        quantity: item.quantity,
        unitPrice: new Decimal(item.unitPrice),
        extraDays: item.extraDays,
        extraDayPrice: new Decimal(item.extraDays > 0 ? item.extraDayPrice : 0),
        discountPercent: new Decimal(amounts.discountPercent),
        subtotal: new Decimal(amounts.subtotal),
        total: new Decimal(amounts.total),
        order: items.length,
      })
    }
  }

  const taxRate =
    data.tax !== undefined && data.tax !== '' && Number.isFinite(Number(data.tax))
      ? Number(data.tax)
      : DEFAULT_TAX_RATE
  const totals = quotationTotals(
    items.map((i) => i.total.toNumber()),
    Number(data.discount) || 0,
    taxRate
  )

  return {
    items,
    subtotal: new Decimal(totals.subtotal),
    discount: new Decimal(totals.discount),
    taxRate: new Decimal(taxRate),
    tax: new Decimal(totals.tax),
    total: new Decimal(totals.total),
  }
}
