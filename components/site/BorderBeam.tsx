import type { CSSProperties } from 'react'

interface BorderBeamProps {
  size?: number
  duration?: number
  borderWidth?: number
  colorFrom?: string
  colorTo?: string
}

/** Haz de luz que recorre el borde del contenedor (Border Beam, 21st.dev / Magic UI). Solo CSS. */
export function BorderBeam({
  size = 220,
  duration = 12,
  borderWidth = 1.5,
  colorFrom = '#3fe0ff',
  colorTo = '#2f80ff',
}: BorderBeamProps) {
  return (
    <div
      aria-hidden="true"
      className="xs-beam"
      style={
        {
          '--size': size,
          '--dur': duration,
          '--bw': borderWidth,
          '--from': colorFrom,
          '--to': colorTo,
        } as CSSProperties
      }
    />
  )
}
