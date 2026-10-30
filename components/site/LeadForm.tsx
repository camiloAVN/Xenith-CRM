'use client'

import { useId, useState, type FormEvent } from 'react'
import { ArrowRight, CircleCheck } from 'lucide-react'
import { BorderBeam } from './BorderBeam'

// Solo nombre y correo son obligatorios; teléfono y mensaje son opcionales.
const VALIDATORS: Record<string, (v: string) => boolean> = {
  name: (v) => v.trim().length >= 2,
  email: (v) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v.trim()),
  phone: (v) => v.trim() === '' || /^[\d\s\-+()]+$/.test(v.trim()),
}

const FIELD_ERRORS: Record<string, string> = {
  name: 'Ingresa tu nombre.',
  email: 'Ingresa un correo válido.',
  phone: 'Ingresa un teléfono válido.',
}

export function LeadForm() {
  const id = useId()
  const [errors, setErrors] = useState<Record<string, boolean>>({})
  const [sending, setSending] = useState(false)
  const [sent, setSent] = useState(false)
  const [apiError, setApiError] = useState('')

  const handleSubmit = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const data = new FormData(e.currentTarget)
    const value = (name: string) => String(data.get(name) ?? '').trim()

    const nextErrors: Record<string, boolean> = {}
    for (const name of Object.keys(VALIDATORS)) {
      if (!VALIDATORS[name](value(name))) nextErrors[name] = true
    }
    setErrors(nextErrors)
    if (Object.keys(nextErrors).length > 0) return

    setSending(true)
    setApiError('')
    try {
      const res = await fetch('/api/cotizacion', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          name: value('name'),
          email: value('email'),
          phone: value('phone') || undefined,
          company: value('company') || undefined,
          message: value('message') || undefined,
        }),
      })
      if (res.ok) {
        setSent(true)
      } else {
        // El servidor manda un motivo útil en 429 (rate limit); si no, genérico.
        const body = await res.json().catch(() => null)
        setApiError(body?.error || 'No se pudo enviar. Intenta de nuevo o escríbenos directamente.')
      }
    } catch {
      setApiError('Error de red. Intenta de nuevo.')
    } finally {
      setSending(false)
    }
  }

  const field = (name: string, label: string, type: string, placeholder: string, optional = false) => (
    <div className={`xs-field${errors[name] ? ' is-invalid' : ''}`}>
      <label htmlFor={`${id}-${name}`}>
        {label} {optional && <em>(opcional)</em>}
      </label>
      <input
        id={`${id}-${name}`}
        name={name}
        type={type}
        placeholder={placeholder}
        autoComplete={name === 'company' ? 'organization' : name === 'phone' ? 'tel' : name}
        aria-invalid={errors[name] || undefined}
        onChange={() => errors[name] && setErrors((prev) => ({ ...prev, [name]: false }))}
      />
      {errors[name] && <span className="xs-field__err">{FIELD_ERRORS[name]}</span>}
    </div>
  )

  return (
    <div className="xs-panel xs-form">
      <BorderBeam />
      {sent ? (
        <div className="xs-form__body">
          <div className="xs-form__ok" role="status">
            <CircleCheck aria-hidden="true" strokeWidth={1.5} />
            <h3>¡Mensaje recibido!</h3>
            <p>Gracias por escribirnos. Te contactaremos muy pronto a tu correo.</p>
          </div>
        </div>
      ) : (
        <form className="xs-form__body" onSubmit={handleSubmit} noValidate>
          <div className="xs-form__head">
            <span>Solicitud de cotización</span>
            <span>Sin compromiso</span>
          </div>
          <div className="xs-form__row">
            {field('name', 'Nombre', 'text', 'Tu nombre')}
            {field('email', 'Correo', 'email', 'tucorreo@empresa.com')}
          </div>
          <div className="xs-form__row">
            {field('company', 'Empresa', 'text', 'Nombre de tu empresa', true)}
            {field('phone', 'Teléfono', 'tel', '+57 300 123 4567', true)}
          </div>
          <div className="xs-field">
            <label htmlFor={`${id}-message`}>
              Mensaje <em>(opcional)</em>
            </label>
            <textarea id={`${id}-message`} name="message" placeholder="Cuéntanos sobre tu evento o proyecto…" />
          </div>
          {apiError && <p className="xs-form__error" role="alert">{apiError}</p>}
          <button type="submit" className="xs-btn xs-btn--primary xs-btn--lg" disabled={sending}>
            {sending ? 'Enviando…' : <>Enviar solicitud <ArrowRight aria-hidden="true" /></>}
          </button>
        </form>
      )}
    </div>
  )
}
