// Archivo: modules/ayuda/frontend/lib/ui/dialogo_faq.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../contenido/contenido_ayuda.dart';
import 'componentes.dart';

/// Abre la ventana de preguntas frecuentes.
Future<void> mostrarFaq(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext contexto) => const DialogoFaq(),
  );
}

class DialogoFaq extends StatelessWidget {
  const DialogoFaq({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: tokens.superficie,
      surfaceTintColor: tokens.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: tokens.bordeControl),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const EncabezadoModal(
              titulo: 'Preguntas frecuentes',
              subtitulo: 'Solución de problemas y dudas del IDE',
              icono: Icons.quiz_outlined,
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                itemCount: ContenidoAyuda.faq.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 10),
                itemBuilder: (BuildContext context, int index) {
                  return _ItemFaq(
                    numero: index + 1,
                    pregunta: ContenidoAyuda.faq[index],
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              decoration: BoxDecoration(
                color: tokens.superficieElevada,
                border: Border(top: BorderSide(color: tokens.bordeControl)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '¿No encuentras tu respuesta? Consulta los enlaces del '
                      'centro de ayuda.',
                      style: TextStyle(
                        color: tokens.textoSecundario,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  BotonModal(
                    texto: 'Cerrar',
                    primario: true,
                    alPresionar: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemFaq extends StatelessWidget {
  const _ItemFaq({required this.numero, required this.pregunta});

  final int numero;
  final PreguntaFrecuente pregunta;

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    return Container(
      decoration: BoxDecoration(
        color: tokens.superficieElevada,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.bordeControl),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          iconColor: tokens.primario,
          collapsedIconColor: tokens.textoSecundario,
          leading: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.primario.withOpacity(0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$numero',
              style: TextStyle(
                color: tokens.primario,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          title: Text(
            pregunta.pregunta,
            style: TextStyle(
              color: tokens.textoPrimario,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                pregunta.respuesta,
                style: TextStyle(
                  color: tokens.textoSecundario,
                  fontSize: 12.5,
                  height: 1.55,
                ),
              ),
            ),
            if (pregunta.enlace != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton.icon(
                    onPressed: () =>
                        abrirEnlaceExterno(context, pregunta.enlace!),
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: Text(
                      pregunta.textoEnlace ?? 'Más información',
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.primario,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
