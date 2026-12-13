import Image from 'next/image'
import Link from 'next/link'

export function SiteFooter() {
  return (
    <footer className="xs-footer">
      <div className="xs-wrap">
        <div className="xs-footer__top">
          <div className="xs-footer__brand">
            <Image src="/images/logo.png" alt="Xenith" width={168} height={56} />
            <p>Estudio de ingeniería en robótica, software e inteligencia artificial. Experiencias que la gente recuerda.</p>
          </div>
          <div className="xs-footer__cols">
            <div>
              <h2>Producto</h2>
              <Link href="/inicio#flagship">Bar Robótico</Link>
              <Link href="/soluciones">Soluciones</Link>
              <Link href="/vector">Vector</Link>
            </div>
            <div>
              <h2>Empresa</h2>
              <Link href="/inicio#nosotros">Nosotros</Link>
              <Link href="/inicio#proceso">Proceso</Link>
              <Link href="/contacto">Contacto</Link>
            </div>
            <div>
              <h2>Equipo</h2>
              <Link href="/equipo/ceo">CEO</Link>
              <Link href="/equipo/cto">CTO</Link>
              <Link href="/equipo/vpe">VP Engineering</Link>
            </div>
            <div>
              <h2>Contacto</h2>
              <a href="mailto:camilo.vargas@xenith.com.co">camilo.vargas@xenith.com.co</a>
              <a href="tel:+573138863565">+57 313 886 3565</a>
            </div>
          </div>
        </div>
        <div className="xs-footer__bottom">
          <span>© {new Date().getFullYear()} Xenith. Todos los derechos reservados.</span>
          <span>Bogotá · Colombia · <Link href="/privacidad">Privacidad</Link></span>
        </div>
      </div>
    </footer>
  )
}
