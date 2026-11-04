'use client'

import { useEffect, useState } from 'react'
import {
  useForm,
  useFieldArray,
  UseFormRegister,
  FieldErrors,
} from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import {
  quotationSchema,
  QuotationFormData,
  QuotationItemFormData,
  Quotation,
  statusLabels,
  QuotationStatus,
} from '@/lib/validations/quotation'
import {
  CATEGORY_SUGGESTIONS,
  DEFAULT_TAX_RATE,
  formatCOP,
  itemAmounts,
  quotationTotals,
} from '@/lib/quotation/calc'
import { Input } from '@/components/ui/Input'
import { Textarea } from '@/components/ui/Textarea'
import { Select } from '@/components/ui/Select'
import { Button } from '@/components/ui/Button'
import { Card } from '@/components/ui/Card'
import { ArrowDown, ArrowUp, FolderPlus, Plus, Trash2 } from 'lucide-react'
import { format, addDays } from 'date-fns'
import { dueDateKey } from '@/lib/utils/due-date'

interface QuotationFormProps {
  quotation?: Quotation | null
  onSubmit: (data: QuotationFormData) => Promise<void>
  onCancel: () => void
  isSubmitting?: boolean
}

let keySeq = 0
const newKey = () => `cat-${Date.now().toString(36)}-${(keySeq++).toString(36)}`

// '' → 0 en vez de NaN: los campos opcionales (días extra, %) pueden quedar vacíos.
const asNumber = (v: unknown) => (v === '' || v === null || v === undefined ? 0 : Number(v))

const emptyItem = (categoryKey: string): QuotationItemFormData => ({
  categoryKey,
  description: '',
  quantity: 1,
  unitPrice: 0,
  extraDays: 0,
  extraDayPrice: 0,
  hasDiscount: false,
  discountPercent: 0,
})

function buildDefaults(quotation: Quotation | null | undefined): QuotationFormData {
  if (!quotation) {
    const key = newKey()
    return {
      title: '',
      description: '',
      clientId: '',
      projectId: '',
      status: 'DRAFT' as QuotationStatus,
      validUntil: format(addDays(new Date(), 30), 'yyyy-MM-dd'),
      discount: '0',
      tax: String(DEFAULT_TAX_RATE),
      notes: '',
      terms: '',
      categories: [{ key, name: '' }],
      items: [emptyItem(key)],
    }
  }

  // Reconstruye las categorías desde los ítems (vienen ordenados por `order`).
  const categories: { key: string; name: string }[] = []
  const keyByName = new Map<string, string>()
  const items = quotation.items.map((item) => {
    const name = item.category?.trim() || ''
    let key = keyByName.get(name)
    if (!key) {
      key = newKey()
      keyByName.set(name, key)
      categories.push({ key, name })
    }
    const discountPercent = Number(item.discountPercent) || 0
    return {
      categoryKey: key,
      description: item.description,
      quantity: Number(item.quantity),
      unitPrice: Number(item.unitPrice),
      extraDays: Number(item.extraDays) || 0,
      extraDayPrice: Number(item.extraDayPrice) || 0,
      hasDiscount: discountPercent > 0,
      discountPercent,
    }
  })
  if (categories.length === 0) {
    const key = newKey()
    categories.push({ key, name: '' })
    items.push(emptyItem(key))
  }

  return {
    title: quotation.title,
    description: quotation.description || '',
    clientId: quotation.clientId,
    projectId: quotation.projectId || '',
    status: quotation.status,
    validUntil: dueDateKey(quotation.validUntil),
    discount: String(Number(quotation.discount) || 0),
    tax: String(quotation.taxRate != null ? Number(quotation.taxRate) : DEFAULT_TAX_RATE),
    notes: quotation.notes || '',
    terms: quotation.terms || '',
    categories,
    items,
  }
}

export function QuotationForm({
  quotation,
  onSubmit,
  onCancel,
  isSubmitting = false,
}: QuotationFormProps) {
  const [clients, setClients] = useState<any[]>([])
  const [projects, setProjects] = useState<any[]>([])
  const [loadingData, setLoadingData] = useState(true)

  const {
    register,
    handleSubmit,
    control,
    watch,
    setValue,
    formState: { errors },
  } = useForm<QuotationFormData>({
    resolver: zodResolver(quotationSchema),
    defaultValues: buildDefaults(quotation),
  })

  const {
    fields: categoryFields,
    append: appendCategory,
    remove: removeCategory,
    move: moveCategory,
  } = useFieldArray({ control, name: 'categories', keyName: 'fieldId' })

  const {
    fields: itemFields,
    append: appendItem,
    remove: removeItem,
  } = useFieldArray({ control, name: 'items', keyName: 'fieldId' })

  const watchedCategories = watch('categories') || []
  const watchedItems = watch('items') || []
  const watchedDiscount = watch('discount')
  const watchedTax = watch('tax')

  const itemTotals = watchedItems.map((item) => itemAmounts(item))
  const taxRate =
    watchedTax === '' || watchedTax === undefined ? 0 : Number(watchedTax) || 0
  const totals = quotationTotals(
    itemTotals.map((a) => a.total),
    Number(watchedDiscount) || 0,
    taxRate
  )

  const categoryTotal = (key: string) =>
    watchedItems.reduce(
      (acc, item, i) => (item.categoryKey === key ? acc + itemTotals[i].total : acc),
      0
    )

  const multipleCategories = categoryFields.length > 1

  const handleAddCategory = () => {
    const key = newKey()
    appendCategory({ key, name: '' })
    appendItem(emptyItem(key))
  }

  const handleRemoveCategory = (index: number) => {
    const key = watchedCategories[index]?.key
    const itemIndexes = watchedItems
      .map((item, i) => (item.categoryKey === key ? i : -1))
      .filter((i) => i >= 0)
    if (
      itemIndexes.length > 0 &&
      !window.confirm(
        `Se borrará la categoría y sus ${itemIndexes.length} concepto(s). ¿Continuar?`
      )
    ) {
      return
    }
    removeItem(itemIndexes)
    removeCategory(index)
  }

  useEffect(() => {
    const fetchData = async () => {
      try {
        const [clientsRes, projectsRes] = await Promise.all([
          fetch('/api/clients'),
          fetch('/api/projects'),
        ])
        if (clientsRes.ok) setClients(await clientsRes.json())
        if (projectsRes.ok) setProjects(await projectsRes.json())
      } catch (error) {
        console.error('Error fetching data:', error)
      } finally {
        setLoadingData(false)
      }
    }
    fetchData()
  }, [])

  if (loadingData) {
    return (
      <div className="flex items-center justify-center py-12">
        <div className="inline-block w-8 h-8 border-4 border-violet-500 border-t-transparent rounded-full animate-spin" />
      </div>
    )
  }

  const statusOptions = Object.entries(statusLabels).map(([value, label]) => ({
    value,
    label,
  }))

  const clientOptions = [
    { value: '', label: 'Selecciona un cliente' },
    ...clients.map((client) => ({
      value: client.id,
      label: `${client.name}${client.company ? ` - ${client.company}` : ''}`,
    })),
  ]

  const projectOptions = [
    { value: '', label: 'Sin proyecto asociado' },
    ...projects.map((project) => ({
      value: project.id,
      label: project.title,
    })),
  ]

  const categoryOptions = watchedCategories.map((cat, i) => ({
    value: cat.key,
    label: cat.name.trim() || `Categoría ${i + 1}`,
  }))

  return (
    <form onSubmit={handleSubmit(onSubmit)} className="space-y-6">
      {/* Basic Information */}
      <Card>
        <Card.Header>
          <h3 className="text-lg font-semibold">Informacion General</h3>
        </Card.Header>
        <Card.Content>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <div className="md:col-span-2">
              <Input
                label="Titulo de la Cotizacion *"
                placeholder="Desarrollo de sitio web corporativo"
                error={errors.title?.message}
                {...register('title')}
              />
            </div>

            <div className="md:col-span-2">
              <Textarea
                label="Descripcion"
                placeholder="Describe el alcance de la cotizacion..."
                rows={3}
                error={errors.description?.message}
                {...register('description')}
              />
            </div>

            <Select
              label="Cliente *"
              options={clientOptions}
              error={errors.clientId?.message}
              {...register('clientId')}
            />

            <Select
              label="Proyecto Asociado"
              options={projectOptions}
              error={errors.projectId?.message}
              {...register('projectId')}
            />

            <Select
              label="Estado *"
              options={statusOptions}
              error={errors.status?.message}
              {...register('status')}
            />

            <Input
              label="Valida hasta *"
              type="date"
              error={errors.validUntil?.message}
              {...register('validUntil')}
            />
          </div>
        </Card.Content>
      </Card>

      {/* Conceptos agrupados por categoría */}
      <datalist id="quotation-category-suggestions">
        {CATEGORY_SUGGESTIONS.map((s) => (
          <option key={s} value={s} />
        ))}
      </datalist>

      <div className="space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 className="text-lg font-semibold">Conceptos</h3>
            <p className="text-sm text-gray-400">
              Cada categoría sale en el PDF como un cuadro con su propio total.
            </p>
          </div>
          <Button type="button" variant="outline" size="sm" onClick={handleAddCategory}>
            <FolderPlus className="w-4 h-4 mr-2" />
            Nueva categoría
          </Button>
        </div>

        {categoryFields.map((category, catIndex) => {
          const catKey = watchedCategories[catIndex]?.key ?? category.key
          const indexes = watchedItems
            .map((item, i) => (item.categoryKey === catKey ? i : -1))
            .filter((i) => i >= 0)

          return (
            <Card key={category.fieldId}>
              <Card.Header>
                <div className="flex flex-col sm:flex-row sm:items-end gap-3">
                  <div className="flex-1">
                    <Input
                      label={multipleCategories ? 'Categoría *' : 'Categoría (opcional)'}
                      placeholder="Ej: Producción, Personal…"
                      list="quotation-category-suggestions"
                      error={errors.categories?.[catIndex]?.name?.message}
                      {...register(`categories.${catIndex}.name`)}
                    />
                  </div>
                  <div className="flex items-center gap-2 sm:pb-1">
                    <span className="text-sm text-gray-400">Total categoría</span>
                    <span className="font-semibold text-green-400 min-w-[7rem] text-right">
                      {formatCOP(categoryTotal(catKey))}
                    </span>
                    {multipleCategories && (
                      <>
                        <Button
                          type="button"
                          variant="ghost"
                          size="sm"
                          disabled={catIndex === 0}
                          onClick={() => moveCategory(catIndex, catIndex - 1)}
                          aria-label="Subir categoría"
                        >
                          <ArrowUp className="w-4 h-4" />
                        </Button>
                        <Button
                          type="button"
                          variant="ghost"
                          size="sm"
                          disabled={catIndex === categoryFields.length - 1}
                          onClick={() => moveCategory(catIndex, catIndex + 1)}
                          aria-label="Bajar categoría"
                        >
                          <ArrowDown className="w-4 h-4" />
                        </Button>
                        <Button
                          type="button"
                          variant="ghost"
                          size="sm"
                          className="text-red-400 hover:text-red-300 hover:bg-red-500/10"
                          onClick={() => handleRemoveCategory(catIndex)}
                          aria-label="Eliminar categoría"
                        >
                          <Trash2 className="w-4 h-4" />
                        </Button>
                      </>
                    )}
                  </div>
                </div>
              </Card.Header>
              <Card.Content>
                <div className="space-y-4">
                  {indexes.length === 0 && (
                    <p className="text-sm text-gray-500">
                      Esta categoría no tiene conceptos todavía.
                    </p>
                  )}

                  {indexes.map((index) => (
                    <ItemRow
                      key={itemFields[index]?.fieldId ?? index}
                      index={index}
                      item={watchedItems[index]}
                      register={register}
                      errors={errors}
                      categoryOptions={multipleCategories ? categoryOptions : null}
                      canRemove={itemFields.length > 1}
                      onRemove={() => removeItem(index)}
                      onToggleDiscount={(checked) => {
                        if (!checked) setValue(`items.${index}.discountPercent`, 0)
                      }}
                    />
                  ))}

                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={() => appendItem(emptyItem(catKey))}
                  >
                    <Plus className="w-4 h-4 mr-2" />
                    Agregar Concepto
                  </Button>
                </div>
              </Card.Content>
            </Card>
          )
        })}

        {(errors.items?.message || errors.items?.root?.message) && (
          <p className="text-sm text-red-400">
            {errors.items?.message || errors.items?.root?.message}
          </p>
        )}
      </div>

      {/* Totals and Additional Info */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        <Card>
          <Card.Header>
            <h3 className="text-lg font-semibold">Informacion Adicional</h3>
          </Card.Header>
          <Card.Content>
            <div className="space-y-4">
              <Textarea
                label="Notas"
                placeholder="Notas adicionales para el cliente..."
                rows={3}
                error={errors.notes?.message}
                {...register('notes')}
              />

              <Textarea
                label="Terminos y Condiciones"
                placeholder="Terminos de pago, garantias, etc..."
                rows={3}
                error={errors.terms?.message}
                {...register('terms')}
              />
            </div>
          </Card.Content>
        </Card>

        <Card>
          <Card.Header>
            <h3 className="text-lg font-semibold">Resumen</h3>
          </Card.Header>
          <Card.Content>
            <div className="space-y-4">
              {multipleCategories && (
                <div className="space-y-1.5 pb-2 border-b border-gray-800">
                  {watchedCategories.map((cat, i) => (
                    <div key={cat.key} className="flex justify-between text-sm">
                      <span className="text-gray-400">
                        {cat.name.trim() || `Categoría ${i + 1}`}
                      </span>
                      <span>{formatCOP(categoryTotal(cat.key))}</span>
                    </div>
                  ))}
                </div>
              )}

              <div className="flex justify-between items-center py-2 border-b border-gray-800">
                <span className="text-gray-400">Subtotal</span>
                <span className="font-medium">{formatCOP(totals.subtotal)}</span>
              </div>

              <div className="flex items-center gap-4">
                <div className="flex-1">
                  <Input
                    label="Descuento general ($)"
                    type="number"
                    min="0"
                    step="1"
                    placeholder="0"
                    error={errors.discount?.message}
                    {...register('discount')}
                  />
                </div>
                <div className="pt-6 text-gray-400">-{formatCOP(totals.discount)}</div>
              </div>

              <div className="flex items-center gap-4">
                <div className="flex-1">
                  <Input
                    label="IVA (%)"
                    type="number"
                    min="0"
                    max="100"
                    step="0.01"
                    error={errors.tax?.message}
                    {...register('tax')}
                  />
                </div>
                <div className="pt-6 text-gray-400">+{formatCOP(totals.tax)}</div>
              </div>

              <div className="flex justify-between items-center py-3 border-t-2 border-violet-500/50">
                <span className="text-lg font-semibold">Total</span>
                <span className="text-2xl font-bold text-green-400">
                  {formatCOP(totals.total)}
                </span>
              </div>
            </div>
          </Card.Content>
        </Card>
      </div>

      <div className="flex justify-end gap-3">
        <Button type="button" variant="outline" onClick={onCancel}>
          Cancelar
        </Button>
        <Button type="submit" variant="primary" isLoading={isSubmitting}>
          {quotation ? 'Actualizar Cotizacion' : 'Crear Cotizacion'}
        </Button>
      </div>
    </form>
  )
}

interface ItemRowProps {
  index: number
  item: QuotationItemFormData | undefined
  register: UseFormRegister<QuotationFormData>
  errors: FieldErrors<QuotationFormData>
  categoryOptions: { value: string; label: string }[] | null
  canRemove: boolean
  onRemove: () => void
  onToggleDiscount: (checked: boolean) => void
}

function ItemRow({
  index,
  item,
  register,
  errors,
  categoryOptions,
  canRemove,
  onRemove,
  onToggleDiscount,
}: ItemRowProps) {
  const err = errors.items?.[index]
  const amounts = itemAmounts(item ?? { quantity: 0, unitPrice: 0 })
  const hasDiscount = !!item?.hasDiscount
  const discountField = register(`items.${index}.hasDiscount`)
  const id = (name: string) => `item-${index}-${name}`

  return (
    <div className="p-4 bg-gray-900/30 rounded-lg border border-gray-800 space-y-4">
      {/* Fila 1: qué es y cuánto */}
      <div className="grid grid-cols-12 gap-4">
        <div className={categoryOptions ? 'col-span-12 md:col-span-6' : 'col-span-12 md:col-span-8'}>
          <Input
            id={id('description')}
            label="Descripcion *"
            placeholder="Alquiler sistema de captura"
            error={err?.description?.message}
            {...register(`items.${index}.description`)}
          />
        </div>
        {categoryOptions && (
          <div className="col-span-8 md:col-span-3">
            <Select
              id={id('category')}
              label="Categoría"
              options={categoryOptions}
              error={err?.categoryKey?.message}
              {...register(`items.${index}.categoryKey`)}
            />
          </div>
        )}
        <div className={categoryOptions ? 'col-span-4 md:col-span-3' : 'col-span-12 md:col-span-4'}>
          <Input
            id={id('quantity')}
            label="Cantidad *"
            type="number"
            min="1"
            step="1"
            error={err?.quantity?.message}
            {...register(`items.${index}.quantity`, { setValueAs: asNumber })}
          />
        </div>
      </div>

      {/* Fila 2: días */}
      <div className="grid grid-cols-12 gap-4">
        <div className="col-span-12 sm:col-span-6 md:col-span-3">
          <Input
            id={id('unitPrice')}
            label="Valor día inicial *"
            type="number"
            min="0"
            step="1"
            placeholder="0"
            error={err?.unitPrice?.message}
            {...register(`items.${index}.unitPrice`, { setValueAs: asNumber })}
          />
        </div>
        <div className="col-span-6 md:col-span-2">
          <Input
            id={id('extraDays')}
            label="Días extra"
            type="number"
            min="0"
            step="1"
            placeholder="0"
            error={err?.extraDays?.message}
            {...register(`items.${index}.extraDays`, { setValueAs: asNumber })}
          />
        </div>
        <div className="col-span-6 sm:col-span-6 md:col-span-3">
          <Input
            id={id('extraDayPrice')}
            label="Valor día extra"
            type="number"
            min="0"
            step="1"
            placeholder="0"
            error={err?.extraDayPrice?.message}
            {...register(`items.${index}.extraDayPrice`, { setValueAs: asNumber })}
          />
        </div>
        <div className="col-span-12 sm:col-span-6 md:col-span-4">
          <span className="block text-sm font-medium text-gray-300 mb-1.5">Subtotal</span>
          <div className="px-4 py-2.5 bg-gray-800/50 border border-gray-700 rounded-lg font-medium">
            {formatCOP(amounts.subtotal)}
          </div>
        </div>
      </div>

      {/* Fila 3: descuento y total */}
      <div className="grid grid-cols-12 gap-4 items-end">
        <div className="col-span-12 sm:col-span-4 md:col-span-3">
          <label
            htmlFor={id('hasDiscount')}
            className="flex items-center gap-2 h-[46px] text-sm text-gray-300 cursor-pointer select-none"
          >
            <input
              id={id('hasDiscount')}
              type="checkbox"
              className="w-4 h-4 rounded border-gray-600 bg-gray-900 accent-violet-500"
              {...discountField}
              onChange={(e) => {
                discountField.onChange(e)
                onToggleDiscount(e.target.checked)
              }}
            />
            Aplicar descuento
          </label>
        </div>
        <div className="col-span-6 sm:col-span-4 md:col-span-2">
          {hasDiscount && (
            <Input
              id={id('discountPercent')}
              label="Descuento (%)"
              type="number"
              min="0"
              max="100"
              step="0.01"
              placeholder="0"
              error={err?.discountPercent?.message}
              {...register(`items.${index}.discountPercent`, { setValueAs: asNumber })}
            />
          )}
        </div>
        <div className="col-span-6 sm:col-span-4 md:col-span-3 pb-3 text-sm text-gray-400">
          {hasDiscount && amounts.discountAmount > 0 && `-${formatCOP(amounts.discountAmount)}`}
        </div>
        <div className="col-span-10 md:col-span-3">
          <span className="block text-sm font-medium text-gray-300 mb-1.5">Total</span>
          <div className="px-4 py-2.5 bg-gray-800/50 border border-gray-700 rounded-lg text-green-400 font-semibold">
            {formatCOP(amounts.total)}
          </div>
        </div>
        <div className="col-span-2 md:col-span-1 flex justify-center pb-1">
          {canRemove && (
            <Button
              type="button"
              variant="ghost"
              size="sm"
              className="text-red-400 hover:text-red-300 hover:bg-red-500/10"
              onClick={onRemove}
              aria-label="Eliminar concepto"
            >
              <Trash2 className="w-4 h-4" />
            </Button>
          )}
        </div>
      </div>
    </div>
  )
}
