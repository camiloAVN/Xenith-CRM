import { z } from 'zod'

// Los campos numéricos llegan como número (el formulario convierte '' en 0).
const money = z.number({ error: 'Ingresa un valor' }).min(0, 'No puede ser negativo')

export const quotationCategorySchema = z.object({
  // Clave estable solo para el formulario: los ítems apuntan a ella, así que
  // renombrar la categoría no los desengancha. En la BD se guarda el nombre.
  key: z.string().min(1),
  name: z.string().trim().max(80, 'Máximo 80 caracteres'),
})

export const quotationItemSchema = z
  .object({
    categoryKey: z.string().min(1),
    description: z.string().trim().min(3, 'La descripción debe tener al menos 3 caracteres'),
    quantity: z.number({ error: 'Ingresa la cantidad' }).int('Debe ser un número entero').min(1, 'La cantidad debe ser al menos 1'),
    unitPrice: money,
    extraDays: z.number({ error: 'Ingresa un número' }).int('Debe ser un número entero').min(0, 'No puede ser negativo'),
    extraDayPrice: money,
    hasDiscount: z.boolean(),
    discountPercent: z.number({ error: 'Ingresa el %' }).min(0, 'Mínimo 0 %').max(100, 'Máximo 100 %'),
  })
  .refine((i) => i.extraDays === 0 || i.extraDayPrice > 0, {
    message: 'Pon el valor de los días extra',
    path: ['extraDayPrice'],
  })

export const quotationSchema = z
  .object({
    title: z.string().min(3, 'El título debe tener al menos 3 caracteres'),
    description: z.string().optional(),
    clientId: z.string().min(1, 'Debes seleccionar un cliente'),
    projectId: z.string().optional(),
    status: z.enum(['DRAFT', 'SENT', 'ACCEPTED', 'REJECTED', 'EXPIRED']),
    validUntil: z.string().min(1, 'Debes especificar la fecha de validez'),
    discount: z.string().optional(),
    tax: z.string().optional(),
    notes: z.string().optional(),
    terms: z.string().optional(),
    categories: z.array(quotationCategorySchema).min(1, 'Debe haber al menos una categoría'),
    items: z.array(quotationItemSchema).min(1, 'Debes agregar al menos un concepto'),
  })
  .superRefine((data, ctx) => {
    const seen = new Map<string, number>()
    data.categories.forEach((cat, index) => {
      const name = cat.name.trim().toLowerCase()
      if (!name) {
        if (data.categories.length > 1) {
          ctx.addIssue({
            code: 'custom',
            message: 'Ponle nombre a la categoría',
            path: ['categories', index, 'name'],
          })
        }
        return
      }
      if (seen.has(name)) {
        ctx.addIssue({
          code: 'custom',
          message: 'Ya hay una categoría con ese nombre',
          path: ['categories', index, 'name'],
        })
      }
      seen.set(name, index)
    })
    const keys = new Set(data.categories.map((c) => c.key))
    data.items.forEach((item, index) => {
      if (!keys.has(item.categoryKey)) {
        ctx.addIssue({
          code: 'custom',
          message: 'Categoría inexistente',
          path: ['items', index, 'categoryKey'],
        })
      }
    })
  })

export type QuotationItemFormData = z.infer<typeof quotationItemSchema>
export type QuotationCategoryFormData = z.infer<typeof quotationCategorySchema>
export type QuotationFormData = z.infer<typeof quotationSchema>

export type QuotationStatus = 'DRAFT' | 'SENT' | 'ACCEPTED' | 'REJECTED' | 'EXPIRED'

export type QuotationItem = {
  id: string
  quotationId: string
  description: string
  category: string | null
  quantity: number
  unitPrice: number
  extraDays: number
  extraDayPrice: number
  discountPercent: number
  subtotal: number
  total: number
  order: number
  createdAt: Date
  updatedAt: Date
}

export type Quotation = {
  id: string
  quotationNumber: string
  title: string
  description: string | null
  clientId: string
  projectId: string | null
  createdBy: string
  status: QuotationStatus
  validUntil: Date
  subtotal: number
  tax: number
  taxRate: number
  discount: number
  total: number
  notes: string | null
  terms: string | null
  createdAt: Date
  updatedAt: Date
  client?: {
    id: string
    name: string
    company: string | null
    email: string
    phone: string | null
    address: string | null
    city: string | null
    country: string | null
    taxId: string | null
  }
  project?: {
    id: string
    title: string
  }
  createdByUser?: {
    id: string
    name: string | null
    email: string
  }
  items: QuotationItem[]
}

export const statusLabels: Record<QuotationStatus, string> = {
  DRAFT: 'Borrador',
  SENT: 'Enviada',
  ACCEPTED: 'Aceptada',
  REJECTED: 'Rechazada',
  EXPIRED: 'Expirada',
}

export const statusColors: Record<QuotationStatus, string> = {
  DRAFT: 'bg-gray-500/10 text-gray-400 border-gray-500/20',
  SENT: 'bg-blue-500/10 text-blue-400 border-blue-500/20',
  ACCEPTED: 'bg-green-500/10 text-green-400 border-green-500/20',
  REJECTED: 'bg-red-500/10 text-red-400 border-red-500/20',
  EXPIRED: 'bg-amber-500/10 text-amber-400 border-amber-500/20',
}
