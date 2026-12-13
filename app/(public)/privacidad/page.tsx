import type { Metadata } from 'next'

export const metadata: Metadata = {
  title: 'Política de privacidad',
  description: 'Cómo Xenith recoge, usa y protege los datos personales, en cumplimiento de la Ley 1581 de 2012.',
}

const ACTUALIZADA = '12 de diciembre de 2026'
const CORREO = 'camilo.vargas@xenith.com.co'

export default function PrivacidadPage() {
  return (
    <>
      <header className="xs-page-hero">
        <div className="xs-grid" />
        <div className="xs-wrap">
          <span className="xs-eyebrow">Legal</span>
          <h1 className="xs-display">Política de privacidad</h1>
          <p className="xs-lead">Última actualización: {ACTUALIZADA}.</p>
        </div>
      </header>

      <section className="xs-section" style={{ paddingTop: 0 }}>
        <div className="xs-wrap">
          <article className="xs-panel xs-legal">
            <h2>1. Responsable del tratamiento</h2>
            <p>
              Xenith, con domicilio en Bogotá, Colombia, es responsable del tratamiento de los datos
              personales que se recogen a través de este sitio y de sus herramientas internas. Contacto:{' '}
              <a href={`mailto:${CORREO}`}>{CORREO}</a>.
            </p>

            <h2>2. Qué datos recogemos</h2>
            <ul>
              <li>
                <strong>Formulario de contacto y cotización:</strong> nombre, correo electrónico, teléfono,
                empresa y el mensaje que nos envías.
              </li>
              <li>
                <strong>Herramientas internas del equipo:</strong> datos de las cuentas de los miembros de
                Xenith necesarios para operar sus herramientas de trabajo.
              </li>
            </ul>

            <h2>3. Para qué los usamos</h2>
            <p>
              Para responder tus solicitudes, preparar cotizaciones, prestar y mejorar nuestros servicios y
              cumplir obligaciones legales. No vendemos ni alquilamos datos personales y no los usamos para
              publicidad de terceros.
            </p>

            <h2>4. Datos de servicios de Google</h2>
            <p>
              Algunas herramientas internas de Xenith se conectan, con autorización expresa de su titular,
              a servicios de Google como Google Calendar, para consultar y crear eventos en el calendario
              de esa misma persona. Esa información se usa solo para prestarle esa función y no se comparte
              con terceros ni se usa para publicidad.
            </p>
            <p>
              El uso y la transferencia de la información recibida de las API de Google se ajustan a la{' '}
              <a href="https://developers.google.com/terms/api-services-user-data-policy" rel="noopener noreferrer" target="_blank">
                Política de datos del usuario de los servicios de las API de Google
              </a>
              , incluidos los requisitos de uso limitado. El titular puede revocar el acceso en cualquier
              momento desde{' '}
              <a href="https://myaccount.google.com/permissions" rel="noopener noreferrer" target="_blank">
                la configuración de su cuenta de Google
              </a>
              .
            </p>

            <h2>5. Con quién los compartimos</h2>
            <p>
              Solo con proveedores que nos ayudan a operar (alojamiento, correo electrónico y servicios de
              procesamiento), bajo obligaciones de confidencialidad y únicamente para las finalidades
              descritas, o cuando una autoridad competente lo exija.
            </p>

            <h2>6. Cuánto tiempo los conservamos</h2>
            <p>
              Mientras sean necesarios para la finalidad con la que se recogieron o mientras la ley lo exija.
              Después se eliminan o se anonimizan.
            </p>

            <h2>7. Tus derechos</h2>
            <p>
              De acuerdo con la Ley 1581 de 2012 y sus decretos reglamentarios, puedes conocer, actualizar,
              rectificar y suprimir tus datos, revocar la autorización y presentar quejas ante la
              Superintendencia de Industria y Comercio. Para ejercerlos, escríbenos a{' '}
              <a href={`mailto:${CORREO}`}>{CORREO}</a>; respondemos dentro de los plazos legales.
            </p>

            <h2>8. Seguridad</h2>
            <p>
              Aplicamos medidas técnicas y administrativas razonables para proteger los datos contra acceso,
              pérdida o uso no autorizado.
            </p>

            <h2>9. Cambios</h2>
            <p>
              Podemos actualizar esta política. La versión vigente es siempre la publicada en esta página,
              con su fecha de actualización.
            </p>
          </article>
        </div>
      </section>
    </>
  )
}
