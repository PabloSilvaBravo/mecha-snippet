# Changelog

## v2.1.0 (11-dic-2026). El menú pasa al Mirador

- Órdenes por URL: `mechasnippet://buscar`, `nuevo`, `gestionar`, `recargar`, `pausar`, `icono` y `pegar/<nombre>`. El Mirador (ClaudeUsageBar) las usa con `open -g`.
- `pegar/<nombre>` pega el snippet en la app que tiene el cursor, sin borrar `//`, y restaura el portapapeles.
- Las tijeras ya no salen en la barra: el menú vive en «✂️ Snippets» del Mirador. Para verlas de nuevo, `open -g "mechasnippet://icono"`.
- Mientras `//` está en pausa existe la marca `pausada` en la carpeta de la app, para que el Mirador ofrezca «Reanudar».

## v2.0.0 — Reescritura nativa en Swift

Mecha Snippet pasó de Python a **Swift nativo** (SwiftUI + AppKit, macOS 26 Tahoe).

- Editor visual de snippets: ventana de gestión (crear, editar, borrar, duplicar, reordenar arrastrando) y mini formulario para sumar uno rápido.
- Panel rediseñado: lista a la izquierda, vista previa a la derecha, recuerda su posición. Liquid Glass nativo.
- Inicio automático al abrir sesión.
- Onboarding que guía los permisos en la primera corrida.
- Robustez: guardado atómico y recuperación de snippets.json dañados (comillas tipográficas).
- App de ~1.2 MB (antes ~23 MB con Python).

## v1.0.0 — Versión inicial (Python)

Primera versión del expansor de texto, escrita en Python + PyObjC.
