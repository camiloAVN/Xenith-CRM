import type { Metadata } from 'next'
import Image from 'next/image'
import Link from 'next/link'
import { ArrowRight, Bot, Cloud, Code2, Cpu, Database, Globe, ScanLine, Smartphone, Zap } from 'lucide-react'

export const metadata: Metadata = {
  title: 'Soluciones',
  description: 'Descubre nuestras soluciones en ingeniería robótica, desarrollo de software, IoT, cloud computing y más.',
}

const SOLUTIONS = [
  { icon: Bot, title: 'Robótica Industrial', description: 'Sistemas robóticos avanzados para automatización de procesos industriales', features: ['Brazos robóticos colaborativos', 'Sistemas de visión artificial', 'Control y monitoreo en tiempo real', 'Integración con sistemas existentes'] },
  { icon: Cpu, title: 'IoT y Sistemas Embebidos', description: 'Dispositivos inteligentes conectados para el Internet de las Cosas', features: ['Desarrollo de firmware', 'Sensores y actuadores', 'Conectividad inalámbrica', 'Análisis de datos en tiempo real'] },
  { icon: Code2, title: 'Aplicaciones Web', description: 'Plataformas web modernas, escalables y de alto rendimiento', features: ['Desarrollo Full-Stack', 'Arquitectura Serverless', 'Progressive Web Apps', 'Dashboards administrativos'] },
  { icon: Smartphone, title: 'Aplicaciones Móviles', description: 'Apps nativas y multiplataforma para iOS y Android', features: ['React Native / Flutter', 'UI/UX personalizado', 'Integración con APIs', 'Notificaciones push'] },
  { icon: Cloud, title: 'Soluciones Cloud', description: 'Infraestructura en la nube escalable y segura', features: ['AWS / Azure / Google Cloud', 'Microservicios', 'CI/CD Pipelines', 'Monitoreo y alertas'] },
  { icon: Database, title: 'Big Data & Analytics', description: 'Procesamiento y análisis de grandes volúmenes de datos', features: ['Data Warehousing', 'Machine Learning', 'Visualización de datos', 'Predicciones y tendencias'] },
  { icon: ScanLine, title: 'Sistema de Inventario', description: 'Control total de activos e inventarios mediante tecnología RFID y software a medida', features: ['Instalación de antenas RFID', 'Tags personalizados por activo', 'Sistema en tiempo real de inventario', 'Gestión de clientes'] },
  { icon: Zap, title: 'Automatización de Procesos', description: 'RPA y automatización de flujos de trabajo empresariales', features: ['Robotic Process Automation', 'Integración de sistemas', 'Optimización de procesos', 'Reducción de costos operativos'] },
  { icon: Globe, title: 'Consultoría Digital', description: 'Asesoramiento estratégico para transformación digital', features: ['Evaluación tecnológica', 'Roadmap de implementación', 'Capacitación de equipos', 'Soporte continuo'] },
]

const FLAGSHIPS = [
  { title: 'Bar Robotizado', src: '/images/servicios/bar-robotizado-2.jpeg', tag: 'Robótica' },
  { title: 'Sistema de Conteo de Personas con IA', src: '/images/servicios/conteo-personas-2.jpeg', tag: 'Inteligencia Artificial' },
  { title: 'Sistema de Control de Inventarios y CRM', src: '/images/servicios/inventarios-crm.jpeg', tag: 'Software a Medida' },
  { title: 'Automatización Industrial', src: '/images/servicios/automatizacion-industrial.jpeg', tag: 'Automatización' },
]

const PHASES = [
  { n: '01', title: 'Análisis', desc: 'Evaluamos tus necesidades y objetivos de negocio' },
  { n: '02', title: 'Diseño', desc: 'Creamos una solución personalizada y escalable' },
  { n: '03', title: 'Desarrollo', desc: 'Implementamos con metodologías ágiles y modernas' },
  { n: '04', title: 'Soporte', desc: 'Mantenimiento y mejora continua del sistema' },
]

export default function SolucionesPage() {
  return (
    <>
      <header className="xs-page-hero">
        <div className="xs-grid" />
        <div className="xs-wrap">
          <span className="xs-eyebrow">Qué construimos</span>
          <h1 className="xs-display">Nuestras <span className="xs-accent">soluciones</span></h1>
          <p className="xs-lead">
            Ofrecemos soluciones tecnológicas integrales adaptadas a las necesidades de tu negocio.
            Desde robótica industrial hasta desarrollo de software avanzado.
          </p>
        </div>
      </header>

      <section className="xs-section" style={{ paddingTop: 0 }}>
        <div className="xs-wrap xs-sol">
          {SOLUTIONS.map(({ icon: Icon, title, description, features }, i) => (
            <article key={title} data-spot="" className="xs-panel xs-reveal">
              <div className="xs-card">
                <div className="xs-card__top">
                  <Icon aria-hidden="true" strokeWidth={1.5} />
                  <span className="xs-card__n">/ {String(i + 1).padStart(2, '0')}</span>
                </div>
                <h2>{title}</h2>
                <p>{description}</p>
                <ul>
                  {features.map((f) => <li key={f}>{f}</li>)}
                </ul>
              </div>
            </article>
          ))}
        </div>
      </section>

      <section className="xs-section xs-section--line">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">En producción</span>
            <h2 className="xs-title">Servicios insignia</h2>
            <p className="xs-lead">Las soluciones más avanzadas que hemos desarrollado para nuestros clientes.</p>
          </div>
          <div className="xs-flagships">
            {FLAGSHIPS.map((s) => (
              <article key={s.title} className="xs-reveal">
                <Image src={s.src} alt={s.title} fill sizes="(max-width: 640px) 100vw, 620px" />
                <div>
                  <span>{s.tag}</span>
                  <h3>{s.title}</h3>
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="xs-section xs-section--line">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">Método</span>
            <h2 className="xs-title">Nuestro proceso</h2>
            <p className="xs-lead">Un enfoque estructurado para garantizar el éxito de cada proyecto.</p>
          </div>
          <div className="xs-steps">
            {PHASES.map((p) => (
              <div key={p.n} className="xs-step xs-reveal">
                <b>/ {p.n}</b>
                <h3>{p.title}</h3>
                <p>{p.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="xs-section xs-section--line xs-cta">
        <div className="xs-grid" />
        <div className="xs-wrap xs-cta__inner">
          <h2 className="xs-title">¿Listo para comenzar tu proyecto?</h2>
          <p className="xs-lead">
            Contáctanos hoy y descubre cómo podemos ayudarte a transformar tus ideas en soluciones tecnológicas reales.
          </p>
          <Link href="/contacto" className="xs-btn xs-btn--primary xs-btn--lg">
            Solicitar cotización <ArrowRight aria-hidden="true" />
          </Link>
        </div>
      </section>
    </>
  )
}
