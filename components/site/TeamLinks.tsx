import Image from 'next/image'
import Link from 'next/link'
import { ArrowRight } from 'lucide-react'
import { teamMembers } from '@/lib/data/team'

/** Accesos directos a los perfiles del equipo, compartidos por las secciones de contacto. */
export function TeamLinks({ label, excludeSlug }: { label: string; excludeSlug?: string }) {
  return (
    <div className="xs-direct">
      <p>{label}</p>
      {teamMembers
        .filter((m) => m.slug !== excludeSlug)
        .map((m) => (
          <Link key={m.slug} href={`/equipo/${m.slug}`}>
            <Image src={m.photo} alt="" width={38} height={38} />
            <div>
              <strong>{m.name}</strong>
              <small>{m.title}</small>
            </div>
            <ArrowRight aria-hidden="true" />
          </Link>
        ))}
    </div>
  )
}
