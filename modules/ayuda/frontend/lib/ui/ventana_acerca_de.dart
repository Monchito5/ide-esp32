// Archivo: modules/ayuda/frontend/lib/ui/ventana_acerca_de.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../contenido/contenido_ayuda.dart';
import 'componentes.dart';
import 'dialogo_creditos.dart';
import 'dialogo_licencias.dart';

/// Abre la ventana modal "Acerca de ESP32 IDE".
Future<void> mostrarAcercaDe(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x99000000),
    builder: (BuildContext contexto) => const DialogoAcercaDe(),
  );
}

/// Ventana modal nativa con la identidad del producto, su version y accesos
/// directos a creditos y licencias.
class DialogoAcercaDe extends StatelessWidget {
  const DialogoAcercaDe({super.key});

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
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const EncabezadoModal(
              titulo: 'Acerca de ESP32 IDE',
              subtitulo: 'Módulo de Ayuda y Documentación',
              icono: Icons.memory,
              conLogo: true,
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            ContenidoAyuda.producto,
                            style: TextStyle(
                              color: tokens.textoPrimario,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        Etiqueta(
                          texto: 'v${ContenidoAyuda.version}',
                          colorFondo: tokens.primario.withOpacity(0.18),
                          colorTexto: tokens.primario,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ContenidoAyuda.descripcion,
                      style: TextStyle(
                        color: tokens.textoSecundario,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Divider(height: 1, color: tokens.bordeControl),
                    const SizedBox(height: 16),
                    const _FilaInfo(
                      icono: Icons.tag,
                      etiqueta: 'Versión',
                      valor: ContenidoAyuda.version,
                    ),
                    const SizedBox(height: 10),
                    const _FilaInfo(
                      icono: Icons.verified_user_outlined,
                      etiqueta: 'Licencia',
                      valor: 'MIT (código abierto)',
                    ),
                    const SizedBox(height: 10),
                    const _FilaInfo(
                      icono: Icons.extension_outlined,
                      etiqueta: 'Módulo',
                      valor: 'Ayuda y documentación',
                    ),
                    const SizedBox(height: 10),
                    const _FilaInfo(
                      icono: Icons.memory,
                      etiqueta: 'Plataforma',
                      valor: 'ESP32 · ESP32-S3',
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Este proyecto se distribuye con fines académicos. '
                      'El código, la documentación y los recursos gráficos '
                      'pueden reutilizarse bajo los términos de la licencia '
                      'MIT.',
                      style: TextStyle(
                        color: tokens.textoSecundario,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        BotonModal(
                          texto: 'Créditos',
                          icono: Icons.groups_outlined,
                          alPresionar: () => mostrarCreditos(context),
                        ),
                        BotonModal(
                          texto: 'Licencias',
                          icono: Icons.description_outlined,
                          alPresionar: () => mostrarLicencias(context),
                        ),
                        BotonModal(
                          texto: 'Cerrar',
                          icono: Icons.check,
                          primario: true,
                          alPresionar: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const PieDialogo(
              texto: '${ContenidoAyuda.copyright} · Todos los derechos '
                  'reservados.',
            ),
          ],
        ),
      ),
    );
  }
}

class _FilaInfo extends StatelessWidget {
  const _FilaInfo({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  final IconData icono;
  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    return Row(
      children: <Widget>[
        Icon(icono, size: 17, color: tokens.textoSecundario),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          child: Text(
            etiqueta,
            style: TextStyle(
              color: tokens.textoSecundario,
              fontSize: 12.5,
            ),
          ),
        ),
        Expanded(
          child: Text(
            valor,
            style: TextStyle(
              color: tokens.textoPrimario,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
