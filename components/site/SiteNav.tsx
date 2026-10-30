'use client'

import { useEffect, useState } from 'react'
import Image from 'next/image'
import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { ArrowRight, LogIn, Menu, X } from 'lucide-react'

const LINKS = [
  { href: '/inicio#flagship', label: 'Bar Robótico' },
  { href: '/soluciones', label: 'Soluciones' },
  { href: '/inicio#proceso', label: 'Proceso' },
  { href: '/inicio#nosotros', label: 'Nosotros' },
  { href: '/contacto', label: 'Contacto' },
  { href: '/vector', label: 'Vector' },
]

export function SiteNav() {
  const [solid, setSolid] = useState(false)
  const [open, setOpen] = useState(false)
  const pathname = usePathname()

  useEffect(() => {
    const onScroll = () => setSolid(window.scrollY > 24)
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])

  const close = () => setOpen(false)

  return (
    <>
      <nav className={`xs-nav${solid ? ' is-solid' : ''}${open ? ' is-open' : ''}`} aria-label="Principal">
        <div className="xs-wrap xs-nav__inner">
          <Link href="/inicio" className="xs-nav__logo" aria-label="Xenith, inicio" onClick={close}>
            <Image src="/images/logo.png" alt="Xenith" width={162} height={54} priority />
          </Link>
          <div className="xs-nav__links">
            {LINKS.map((l) => (
              <Link key={l.href} href={l.href} aria-current={pathname === l.href ? 'page' : undefined}>
                {l.label}
              </Link>
            ))}
          </div>
          <div className="xs-nav__right">
            <Link href="/login" className="xs-nav__login">
              <LogIn aria-hidden="true" /> Iniciar sesión
            </Link>
            <Link href="/inicio#contacto" className="xs-btn xs-btn--primary">
              Cotizar <ArrowRight aria-hidden="true" />
            </Link>
          </div>
          <button
            className="xs-nav__toggle"
            aria-label={open ? 'Cerrar menú' : 'Abrir menú'}
            aria-expanded={open}
            onClick={() => setOpen((o) => !o)}
          >
            {open ? <X aria-hidden="true" /> : <Menu aria-hidden="true" />}
          </button>
        </div>
      </nav>

      <div className={`xs-menu${open ? ' is-open' : ''}`}>
        {LINKS.map((l) => (
          <Link key={l.href} href={l.href} onClick={close}>
            {l.label}
          </Link>
        ))}
        <Link href="/login" onClick={close}>
          Iniciar sesión
        </Link>
        <Link href="/inicio#contacto" className="xs-btn xs-btn--primary xs-btn--lg" onClick={close}>
          Solicitar cotización <ArrowRight aria-hidden="true" />
        </Link>
      </div>
    </>
  )
}
