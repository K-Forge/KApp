# KApp · Diseño móvil

Maquetas de **Login** e **Inicio** para los dos clientes nativos, estáticas: sirven para
escribir la vista mirándolas, no para navegar. La del **Semáforo** es un prototipo que se toca.

## Archivos

| Archivo | Qué es |
|---|---|
| `Main.dc.html` | Login · iOS (390×844) |
| `LoginAndroid.dc.html` | Login · Android (360×800) |
| `HomeIOS.dc.html` | Inicio · iOS (390×844) |
| `HomeAndroid.dc.html` | Inicio · Android (360×800) |
| `EstadosLogin.dc.html` | Enviando, 401, 403, sin conexión |
| `EstadosHome.dc.html` | Cargando, hoy sin clases, sin horario (404) |
| `Semaforo-lienzo.html` | Semáforo como lienzo (#311), interactivo: se arrastra, se amplía y se planea. Al final, bocetos de Inicio (#312) y Horario (#313). El pensum es el 1015 real; el estudiante es inventado |
| `ObjetosPerdidos.html` | Objetos perdidos (#379): buscar, reclamar, código de entrega, entregar |
| `ReportesDanos.html` | Reportes de daños (#417), para iOS y Android: entrada, mirar primero, sumarse, enviar, respuesta perdida, Mis reportes y retirar. Datos inventados, sin nombres de personas |
| `Inicio-en-vivo.html` | Inicio y barra inferior (#496), interactivo y aprobado el 2026-12-26: la K y el panel de arriba cambian con lo que pasa ahora (salir a clase, en clase, evento, libre). Reemplaza a `HomeIOS` y `HomeAndroid`. Las siluetas salen del mapa de KApp y el suelo, de IDECA (CC BY 4.0); las clases y los eventos son inventados |
| `Tokens.dc.html` | Paleta, semántica, tipografía, contraste |
| `canvas.json` | Posición de cada lámina y las notas al margen |

Cada lámina se abre sola en el navegador. Las `.dc.html` son estáticas y se editan a mano: son la fuente, y
`canvas.json` guarda dónde va cada una y las notas al margen.

## Reglas de color

Los siete colores salen de [`docs/K-COLORS.md`](../../K-COLORS.md). Tres niveles:

- **Morado `#522567`** — marca. La banda superior y el campo del login.
- **Rosa `#D51A65`** — acciones, y nada más. Botones, pestaña activa, enlaces.
- **Color de materia** — lo manda la API en `ClassOccurrence.color`. El cliente lo pinta,
  no lo elige.

Nunca blanco sobre el verde `#C9D329` (1.5:1). Sobre verde va morado.

## Pendientes de backend

1. `auth.openapi.yaml` no tiene refresh token y `expiresIn` es de una hora para todos. La
   maqueta deja la sesión del estudiante guardada: hace falta token largo o refresh para
   `ROLE_STUDENT`, dejando la expiración corta para `ROLE_ADMIN`.
2. Si `schedule-service` puede devolver `#D51A65` como color de una materia, el rosa deja de
   significar "tocable". Conviene acotar la paleta de materias a los seis colores no-rosa.
