import type { Metadata } from 'next'
import { Clock, Mail, MapPin, Phone, Plus } from 'lucide-react'
import { LeadForm } from '@/components/site/LeadForm'
import { TeamLinks } from '@/components/site/TeamLinks'

export const metadata: Metadata = {
  title: 'Contacto',
  description: 'Contáctanos para discutir tu proyecto. Estamos listos para ayudarte a transformar tus ideas en realidad.',
}

const INFO = [
  { icon: Mail, title: 'Email', value: 'camilo.vargas@xenith.com.co', link: 'mailto:camilo.vargas@xenith.com.co' },
  { icon: Phone, title: 'Teléfono', value: '+57 3138863565', link: 'tel:+573138863565' },
  { icon: MapPin, title: 'Ubicación', value: 'Bogotá, Colombia', link: null },
  { icon: Clock, title: 'Horario', value: 'Lun - Vie: 9:00 - 18:00', link: null },
]

const WHY = [
  'Respuesta en menos de 24 horas',
  'Consultoría inicial gratuita',
  'Cotización sin compromiso',
  'Equipo experto y certificado',
]

const FAQ = [
  { q: '¿Cuánto tiempo toma un proyecto típico?', a: 'Depende del alcance, pero la mayoría de proyectos se completan en 2-6 meses.' },
  { q: '¿Ofrecen soporte post-implementación?', a: 'Sí, ofrecemos planes de mantenimiento y soporte continuo para todos nuestros proyectos.' },
  { q: '¿Trabajan con empresas de cualquier tamaño?', a: 'Sí, desde startups hasta grandes corporaciones. Adaptamos nuestras soluciones a cada cliente.' },
  { q: '¿Cómo se maneja la confidencialidad?', a: 'Firmamos acuerdos de confidencialidad (NDA) antes de discutir detalles de tu proyecto.' },
]

export default function ContactoPage() {
  return (
    <>
      <header className="xs-page-hero">
        <div className="xs-grid" />
        <div className="xs-wrap">
          <span className="xs-eyebrow">Hablemos</span>
          <h1 className="xs-display">Contáctanos</h1>
          <p className="xs-lead">
            ¿Tienes un proyecto en mente? Estamos aquí para ayudarte. Completa el formulario y nos
            pondremos en contacto contigo pronto.
          </p>
        </div>
      </header>

      <section className="xs-section" style={{ paddingTop: 0 }}>
        <div className="xs-wrap xs-contact xs-contact--form-first">
          <aside className="xs-panel">
            <div className="xs-info">
              <ul className="xs-info__list">
                {INFO.map(({ icon: Icon, title, value, link }) => (
                  <li key={title}>
                    <Icon aria-hidden="true" strokeWidth={1.6} />
                    <div>
                      <span>{title}</span>
                      {link ? <a href={link}>{value}</a> : <p>{value}</p>}
                    </div>
                  </li>
                ))}
              </ul>
              <TeamLinks label="Equipo directivo" />
              <div className="xs-why">
                <h2>¿Por qué elegirnos?</h2>
                <ul>
                  {WHY.map((w) => <li key={w}>{w}</li>)}
                </ul>
              </div>
            </div>
          </aside>
          <LeadForm />
        </div>
      </section>

      <section className="xs-section xs-section--line">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">Dudas comunes</span>
            <h2 className="xs-title">Preguntas frecuentes</h2>
          </div>
          <div className="xs-faq">
            {FAQ.map((f) => (
              <details key={f.q}>
                <summary>{f.q}<Plus aria-hidden="true" /></summary>
                <p>{f.a}</p>
              </details>
            ))}
          </div>
        </div>
      </section>
    </>
  )
}
