import { notFound } from 'next/navigation'
import Image from 'next/image'
import Link from 'next/link'
import { ArrowLeft, ArrowRight } from 'lucide-react'
import { getTeamMember, teamMembers } from '@/lib/data/team'
import { TeamLinks } from '@/components/site/TeamLinks'
import type { Metadata } from 'next'

interface Props {
  params: Promise<{ slug: string }>
}

export async function generateStaticParams() {
  return teamMembers.map((m) => ({ slug: m.slug }))
}

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const { slug } = await params
  const member = getTeamMember(slug)
  if (!member) return {}
  return {
    title: `${member.name} — ${member.roleLabel}`,
    description: member.tagline,
  }
}

export default async function TeamMemberPage({ params }: Props) {
  const { slug } = await params
  const member = getTeamMember(slug)
  if (!member) notFound()

  return (
    <section className="xs-section" style={{ paddingTop: 'calc(var(--nav-h) + 24px)' }}>
      <div className="xs-grid" />
      <div className="xs-wrap" style={{ maxWidth: 1080 }}>
        <Link href="/inicio#equipo" className="xs-back">
          <ArrowLeft aria-hidden="true" /> Volver al equipo
        </Link>

        <div className="xs-panel xs-profile">
          <div className="xs-profile__in">
            <div className="xs-profile__photo">
              <Image src={member.photo} alt={member.name} fill priority sizes="(max-width: 760px) 100vw, 300px" />
            </div>
            <div className="xs-profile__body">
              <span className="xs-eyebrow">{member.roleLabel}</span>
              <h1>{member.name}</h1>
              <p className="xs-profile__label">{member.role} · Xenith</p>
              <p className="xs-profile__tag">{member.tagline}</p>
              <div className="xs-profile__links">
                {member.social.map((s) => {
                  const external = s.href.startsWith('http')
                  return (
                    <a
                      key={s.label}
                      href={s.href}
                      target={external ? '_blank' : undefined}
                      rel={external ? 'noopener noreferrer' : undefined}
                      className="xs-btn xs-btn--ghost"
                    >
                      <s.icon aria-hidden="true" /> {s.label}
                    </a>
                  )
                })}
              </div>
            </div>
          </div>
        </div>

        <div className="xs-profile__grid">
          <div className="xs-panel">
            <div className="xs-block">
              <h2>Perfil profesional</h2>
              {member.bio.map((p, i) => <p key={i}>{p}</p>)}
            </div>
          </div>

          <div className="xs-side">
            <div className="xs-panel">
              <div className="xs-block">
                <h2>Especialidades</h2>
                <ul className="xs-skills">
                  {member.skills.map((skill) => <li key={skill}>{skill}</li>)}
                </ul>
              </div>
            </div>

            <div className="xs-panel">
              <div className="xs-block">
                <h2>¿Quieres conectar?</h2>
                <p>Envíanos un mensaje y nuestro equipo te pondrá en contacto.</p>
                <Link href="/inicio#contacto" className="xs-btn xs-btn--primary">
                  Contactar a Xenith <ArrowRight aria-hidden="true" />
                </Link>
              </div>
            </div>

            <div className="xs-panel">
              <div className="xs-block">
                <TeamLinks label="Conoce al equipo" excludeSlug={member.slug} />
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  )
}
