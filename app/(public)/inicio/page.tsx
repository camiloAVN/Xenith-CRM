import type { Metadata } from 'next'
import Image from 'next/image'
import Link from 'next/link'
import {
  ArrowRight,
  Bot,
  BrainCircuit,
  Code2,
  Crosshair,
  Layers,
  Mail,
  MonitorSmartphone,
  Sparkles,
  Tablet,
  Activity,
  Martini,
} from 'lucide-react'
import { teamMembers } from '@/lib/data/team'
import { LeadForm } from '@/components/site/LeadForm'
import { TeamLinks } from '@/components/site/TeamLinks'

export const metadata: Metadata = {
  title: { absolute: 'XENITH — Robótica, software e IA que se vuelven espectáculo' },
  description:
    'Diseñamos robótica, software e inteligencia artificial que convierten eventos y activaciones de marca en experiencias que nadie olvida.',
}

const MARQUEE = ['Robótica', 'Inteligencia Artificial', 'Software a la medida', 'Experiencias Interactivas', 'Automatización', 'Activaciones de Marca']

const FEATURES = [
  { icon: Crosshair, title: 'Precisión milimétrica', desc: 'Servidos consistentes, dosificación exacta y cero desperdicio en cada preparación.' },
  { icon: Tablet, title: 'Menú por pantalla', desc: 'Los invitados eligen y personalizan su trago desde una interfaz táctil intuitiva.' },
  { icon: Sparkles, title: 'Show en vivo', desc: 'Coreografía de movimientos, luces sincronizadas y branding personalizable.' },
  { icon: Activity, title: 'Marca + datos', desc: 'Personaliza la experiencia con tu marca y captura datos de cada interacción.' },
]

const SERVICES = [
  { n: '01', icon: Martini, title: 'Bar Robótico', desc: 'Nuestro brazo robótico bartender: un imán de miradas que sirve, entretiene y deja a todos hablando del evento.', wide: true, image: '/images/servicios/bar-robotizado-2.jpeg' },
  { n: '02', icon: MonitorSmartphone, title: 'Experiencias Interactivas', desc: 'Instalaciones, pantallas táctiles, realidad aumentada y juegos que ponen al público en el centro.' },
  { n: '03', icon: Code2, title: 'Software a la Medida', desc: 'Aplicaciones web, móviles y de control diseñadas alrededor de tu operación, no al revés.' },
  { n: '04', icon: BrainCircuit, title: 'Inteligencia Artificial', desc: 'Visión por computadora, modelos a medida y automatización inteligente integrada a tu producto.', wide: true, image: '/images/servicios/conteo-personas-2.jpeg' },
  { n: '05', icon: Bot, title: 'Robótica & Automatización', desc: 'Diseñamos, programamos e integramos sistemas robóticos para entretenimiento e industria.' },
  { n: '06', icon: Layers, title: 'Activaciones de Marca', desc: 'Experiencias llave en mano que hacen brillar tu marca en ferias, lanzamientos y eventos.', wide: true, image: '/images/servicios/automatizacion-industrial.jpeg' },
]

const STEPS = [
  { n: '01', title: 'Descubrimos', desc: 'Entendemos tu visión, tu público y tus objetivos. Definimos qué hará que la experiencia sea inolvidable.' },
  { n: '02', title: 'Diseñamos', desc: 'Concepto, ingeniería y prototipo. Combinamos hardware, software e IA en una solución a tu medida.' },
  { n: '03', title: 'Construimos', desc: 'Desarrollo, integración y pruebas rigurosas. Iteramos hasta que cada detalle funcione perfecto.' },
  { n: '04', title: 'Desplegamos', desc: 'Montaje, operación en sitio y soporte. Llevamos la experiencia a tu evento sin que te preocupes por nada.' },
]

const VALUES = [
  { n: '01', title: 'Hecho a la medida', desc: 'Nada de plantillas. Cada proyecto se diseña desde cero para tu objetivo.' },
  { n: '02', title: 'Tecnología con propósito', desc: 'Usamos lo último en robótica e IA solo cuando hace mejor la experiencia.' },
  { n: '03', title: 'De principio a fin', desc: 'Concepto, ingeniería, operación y soporte. Un solo equipo, cero dolores de cabeza.' },
]

const STATS = [
  { value: '100%', label: 'Soluciones a la medida' },
  { value: '4', label: 'Disciplinas integradas' },
  { value: '24/7', label: 'Soporte en sitio' },
  { value: '∞', label: 'Ideas por construir' },
]

export default function InicioPage() {
  return (
    <>
      {/* HERO */}
      <header className="xs-hero" id="top">
        <div className="xs-hero__media">
          <Image
            src="/images/render_final.jpeg"
            alt="Bar robótico Xenith"
            fill
            priority
            quality={60}
            sizes="(max-width: 900px) 100vw, 62vw"
          />
        </div>
        <div className="xs-grid" />
        <div className="xs-wrap xs-hero__inner">
          <div className="xs-hero__copy">
            <span className="xs-eyebrow">Robótica · Software · IA</span>
            <h1 className="xs-display">
              Ingeniería que se vuelve{' '}
              <span className="xs-glitch" data-text="espectáculo.">espectáculo.</span>
            </h1>
            <p className="xs-lead xs-hero__sub">
              Diseñamos robótica, software e inteligencia artificial que convierten eventos y
              activaciones de marca en experiencias que nadie olvida. Nuestro{' '}
              <strong>bar robótico</strong> es apenas el comienzo.
            </p>
            <div className="xs-hero__cta">
              <a href="#contacto" className="xs-btn xs-btn--primary xs-btn--lg">
                Solicitar cotización <ArrowRight aria-hidden="true" />
              </a>
              <a href="#flagship" className="xs-btn xs-btn--ghost xs-btn--lg">Ver el bar robótico</a>
            </div>
          </div>
        </div>
        <div className="xs-metrics">
          <div className="xs-wrap">
            <div><b>120</b><span>Cócteles / hora</span></div>
            <div><b>±0.1mm</b><span>Precisión</span></div>
            <div><b>360°</b><span>Experiencia inmersiva</span></div>
          </div>
        </div>
      </header>

      {/* MARQUEE */}
      <div className="xs-marquee" aria-hidden="true">
        <div className="xs-marquee__track">
          {[...MARQUEE, ...MARQUEE].map((item, i) => <span key={i}>{item}</span>)}
        </div>
      </div>

      {/* FLAGSHIP */}
      <section className="xs-section" id="flagship">
        <div className="xs-wrap xs-flag">
          <div className="xs-frame xs-reveal">
            <Image
              src="/images/render_2.png"
              alt="Brazo robótico bartender Xenith"
              fill
              sizes="(max-width: 900px) 100vw, 640px"
            />
          </div>
          <div>
            <span className="xs-eyebrow">Producto estrella</span>
            <h2 className="xs-title" style={{ marginTop: 16 }}>Tu bartender<br />es un robot.</h2>
            <p className="xs-lead" style={{ marginTop: 16 }}>
              Un brazo robótico de grado industrial que prepara cócteles con precisión milimétrica
              mientras convierte cada trago en un show de movimiento, luz y tecnología. Los invitados
              piden desde una pantalla, lo ven actuar y reciben una experiencia que se vuelve el centro del evento.
            </p>
            <ul className="xs-feats">
              {FEATURES.map(({ icon: Icon, title, desc }) => (
                <li key={title}>
                  <Icon aria-hidden="true" strokeWidth={1.6} />
                  <h3>{title}</h3>
                  <p>{desc}</p>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </section>

      {/* SERVICIOS */}
      <section className="xs-section xs-section--line" id="servicios">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">Qué hacemos</span>
            <h2 className="xs-title">Soluciones de ingeniería, de extremo a extremo.</h2>
            <p className="xs-lead">
              Combinamos hardware, software e IA para resolver problemas reales y crear experiencias
              memorables. Empezamos en entretenimiento — pero la ingeniería no tiene límites.
            </p>
          </div>
          <div className="xs-bento">
            {SERVICES.map(({ n, icon: Icon, title, desc, wide, image }) => (
              <article key={n} data-spot="" className={`xs-panel xs-bento__item xs-reveal${wide ? ' xs-bento__item--wide' : ''}`}>
                {image && (
                  <div className="xs-bento__media">
                    <Image src={image} alt="" fill quality={55} sizes="(max-width: 900px) 100vw, 800px" />
                  </div>
                )}
                <div className="xs-card">
                  <div className="xs-card__top">
                    <Icon aria-hidden="true" strokeWidth={1.5} />
                    <span className="xs-card__n">/ {n}</span>
                  </div>
                  <h3>{title}</h3>
                  <p>{desc}</p>
                </div>
              </article>
            ))}
          </div>
          <div style={{ marginTop: 22 }}>
            <Link href="/soluciones" className="xs-link">
              Ver todas las soluciones <ArrowRight aria-hidden="true" />
            </Link>
          </div>
        </div>
      </section>

      {/* PROCESO */}
      <section className="xs-section xs-section--line" id="proceso">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">Cómo trabajamos</span>
            <h2 className="xs-title">De la idea al show, en cuatro fases.</h2>
          </div>
          <div className="xs-steps">
            {STEPS.map((s) => (
              <div key={s.n} className="xs-step xs-reveal">
                <b>/ {s.n}</b>
                <h3>{s.title}</h3>
                <p>{s.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* GALLERY — oculta temporalmente hasta tener fotos de eventos reales.
          No borrar: se reactivará más adelante. Al reactivarla hay que pasar sus
          clases a las de site.css (las actuales venían de landing.css).
      <section className="section section--tight" id="galeria">
        <div className="wrap">
          <div className="section-head reveal">
            <span className="eyebrow">En acción</span>
            <h2 className="h-section">Momentos que creamos.</h2>
            <p className="lead">Nuestra galería de proyectos y eventos donde la ingeniería se convierte en espectáculo.</p>
          </div>
          <div className="gallery__grid reveal">
            <div className="gitem gitem--xl">
              <div className="hero__placeholder gitem__placeholder">Evento principal</div>
              <span className="gitem__cap">Evento principal</span>
            </div>
            <div className="gitem"><div className="gitem__placeholder">Foto</div></div>
            <div className="gitem"><div className="gitem__placeholder">Foto</div></div>
            <div className="gitem gitem--w">
              <div className="gitem__placeholder">Foto panorámica</div>
              <span className="gitem__cap">Activación de marca</span>
            </div>
            <div className="gitem"><div className="gitem__placeholder">Foto</div></div>
            <div className="gitem"><div className="gitem__placeholder">Foto</div></div>
            <div className="gitem gitem--w">
              <div className="gitem__placeholder">Foto panorámica</div>
              <span className="gitem__cap">Detalle del robot</span>
            </div>
          </div>
        </div>
      </section>
      */}

      {/* NOSOTROS */}
      <section className="xs-section xs-section--line" id="nosotros">
        <div className="xs-wrap">
          <div className="xs-about">
            <div>
              <span className="xs-eyebrow">Sobre Xenith</span>
              <h2 className="xs-title" style={{ marginTop: 16 }}>Ingenieros obsesionados con el &quot;wow&quot;.</h2>
              <p className="xs-lead" style={{ marginTop: 18 }}>
                Somos un estudio de ingeniería que une robótica, software e inteligencia artificial para
                crear cosas que antes no existían. Nacimos en el entretenimiento porque ahí la ingeniería
                se siente, se vive y se comparte — pero resolvemos cualquier reto técnico que te imagines.
              </p>
              <ul className="xs-values">
                {VALUES.map((v) => (
                  <li key={v.n}>
                    <b>/ {v.n}</b>
                    <div>
                      <h3>{v.title}</h3>
                      <p>{v.desc}</p>
                    </div>
                  </li>
                ))}
              </ul>
            </div>
            <div className="xs-stats">
              {STATS.map((s) => (
                <div key={s.label} className="xs-panel xs-reveal">
                  <div className="xs-stat">
                    <b>{s.value}</b>
                    <span>{s.label}</span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* EQUIPO */}
      <section className="xs-section xs-section--line" id="equipo">
        <div className="xs-wrap">
          <div className="xs-head xs-reveal">
            <span className="xs-eyebrow">El equipo</span>
            <h2 className="xs-title">Las personas detrás de la ingeniería.</h2>
          </div>
          <div className="xs-team">
            {teamMembers.map((m) => (
              <article key={m.slug} data-spot="" className="xs-panel xs-member xs-reveal">
                <div className="xs-member__photo">
                  <Image src={m.photo} alt={m.name} fill sizes="(max-width: 900px) 460px, 400px" />
                </div>
                <div className="xs-member__body">
                  <span className="xs-member__role">{m.role}</span>
                  <h3>{m.name}</h3>
                  <p className="xs-member__title">{m.title}</p>
                  <p className="xs-member__tagline">{m.tagline}</p>
                  <div className="xs-member__foot">
                    <div className="xs-member__socials">
                      {m.social.map((s) => {
                        const external = s.href.startsWith('http')
                        return (
                          <a
                            key={s.label}
                            href={s.href}
                            target={external ? '_blank' : undefined}
                            rel={external ? 'noopener noreferrer' : undefined}
                            aria-label={`${s.label} de ${m.name}`}
                          >
                            <s.icon aria-hidden="true" strokeWidth={1.8} />
                          </a>
                        )
                      })}
                    </div>
                    <Link href={`/equipo/${m.slug}`} className="xs-link" aria-label={`Ver perfil de ${m.name}`}>
                      Ver perfil <ArrowRight aria-hidden="true" />
                    </Link>
                  </div>
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>

      {/* CONTACTO */}
      <section className="xs-section xs-section--line" id="contacto">
        <div className="xs-wrap xs-contact xs-contact--form-first">
          <aside className="xs-contact__aside">
            <span className="xs-eyebrow">Hablemos</span>
            <h2 className="xs-title">¿Listo para sorprender?</h2>
            <p className="xs-lead">
              Cuéntanos qué tienes en mente. Te respondemos con una propuesta a la medida —
              desde un bar robótico hasta una solución de software completa.
            </p>
            <a href="mailto:camilo.vargas@xenith.com.co" className="xs-mail">
              <Mail aria-hidden="true" /> camilo.vargas@xenith.com.co
            </a>
            <TeamLinks label="Habla directamente con el equipo" />
          </aside>
          <LeadForm />
        </div>
      </section>

      {/* CTA */}
      <section className="xs-section xs-section--line xs-cta">
        <div className="xs-grid" />
        <div className="xs-wrap xs-cta__inner">
          <span className="xs-eyebrow">Xenith</span>
          <h2 className="xs-title">El futuro se sirve aquí.</h2>
          <a href="#contacto" className="xs-btn xs-btn--primary xs-btn--lg">
            Solicitar cotización <ArrowRight aria-hidden="true" />
          </a>
          <div className="xs-cta__team">
            <span>Conoce al equipo</span>
            <Link href="/equipo/ceo">CEO</Link>
            <Link href="/equipo/cto">CTO</Link>
            <Link href="/equipo/vpe">VP Engineering</Link>
          </div>
        </div>
      </section>
    </>
  )
}
