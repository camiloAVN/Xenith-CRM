'use client'

import { useEffect } from 'react'

/**
 * Spotlight de las tarjetas (adaptado de Spotlight Card de 21st.dev). Un solo
 * listener delegado en vez de uno por tarjeta, limitado a un cuadro por frame.
 * En pantallas táctiles no se registra: no hay puntero que seguir.
 */
export function SiteEffects() {
  useEffect(() => {
    if (!window.matchMedia('(hover: hover) and (pointer: fine)').matches) return

    let frame = 0
    const onMove = (e: PointerEvent) => {
      if (frame) return
      frame = requestAnimationFrame(() => {
        frame = 0
        const card = (e.target as Element | null)?.closest?.<HTMLElement>('[data-spot]')
        if (!card) return
        const r = card.getBoundingClientRect()
        card.style.setProperty('--mx', `${e.clientX - r.left}px`)
        card.style.setProperty('--my', `${e.clientY - r.top}px`)
      })
    }

    document.addEventListener('pointermove', onMove, { passive: true })
    return () => {
      document.removeEventListener('pointermove', onMove)
      cancelAnimationFrame(frame)
    }
  }, [])

  return null
}
