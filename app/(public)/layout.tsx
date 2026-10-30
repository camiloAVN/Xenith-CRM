import type { ReactNode } from 'react'
import { Chakra_Petch, Manrope, JetBrains_Mono } from 'next/font/google'
import { SiteNav } from '@/components/site/SiteNav'
import { SiteFooter } from '@/components/site/SiteFooter'
import { SiteEffects } from '@/components/site/SiteEffects'
import './site.css'

const display = Chakra_Petch({
  subsets: ['latin'],
  variable: '--xs-display',
  weight: ['500', '600', '700'],
  display: 'swap',
})

const body = Manrope({
  subsets: ['latin'],
  variable: '--xs-body',
  display: 'swap',
  // Solo se precarga la fuente de títulos: la imagen del hero (LCP) no debe competir con más descargas.
  preload: false,
})

const mono = JetBrains_Mono({
  subsets: ['latin'],
  variable: '--xs-mono',
  weight: ['400'],
  display: 'swap',
  preload: false,
})

export default function PublicLayout({ children }: { children: ReactNode }) {
  return (
    <div className={`xs ${display.variable} ${body.variable} ${mono.variable}`}>
      <SiteNav />
      <main>{children}</main>
      <SiteFooter />
      <SiteEffects />
    </div>
  )
}
