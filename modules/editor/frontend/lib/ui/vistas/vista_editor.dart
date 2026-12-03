// Archivo: modules/editor/frontend/lib/ui/vistas/vista_editor.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../../nucleo/editor_state.dart';
import '../../nucleo/shortcut_manager.dart';
import '../../servicios/api_editor.dart';
import '../componentes/dialogo_ir_a_linea.dart';
import '../componentes/dialogo_reemplazar_archivos.dart';
import '../componentes/find_replace_bar.dart';
import '../componentes/menu_edit_widget.dart';

/// Vista principal del modulo de edicion de codigo.
class VistaEditor extends StatefulWidget {
  const VistaEditor({
    super.key,
    required this.editorState,
    required this.api,
    this.cargarConfiguracionInicial = true,
    this.mostrarMenuLocal = true,
  });

  final EditorState editorState;
  final ApiEditor api;
  final bool cargarConfiguracionInicial;
  final bool mostrarMenuLocal;

  @override
  State<VistaEditor> createState() => _VistaEditorState();
}

class _VistaEditorState extends State<VistaEditor> {
  final ScrollController _scrollControllerTexto = ScrollController();
  final ScrollController _scrollControllerLineas = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollControllerTexto.addListener(_sincronizarScrollLineas);
    final ws = widget.editorState.espacioTrabajo;
    if (ws != null && ws.accionesEditor != null) {
      final actual = ws.accionesEditor!;
      ws.accionesEditor = AccionesEditorIde(
        deshacer: actual.deshacer,
        rehacer: actual.rehacer,
        cortar: actual.cortar,
        copiar: actual.copiar,
        pegar: actual.pegar,
        seleccionarTodo: actual.seleccionarTodo,
        alternarComentario: actual.alternarComentario,
        aumentarSangria: actual.aumentarSangria,
        disminuirSangria: actual.disminuirSangria,
        autoFormato: actual.autoFormato,
        abrirBuscarReemplazar: actual.abrirBuscarReemplazar,
        irALinea: actual.irALinea,
        abrirIrALinea: _abrirDialogoIrALinea,
      );
    }
    if (widget.cargarConfiguracionInicial) {
      widget.editorState.cargarConfiguracion(widget.api);
    }
  }

  void _sincronizarScrollLineas() {
    if (_scrollControllerLineas.hasClients &&
        _scrollControllerLineas.offset != _scrollControllerTexto.offset) {
      _scrollControllerLineas.jumpTo(_scrollControllerTexto.offset);
    }
  }

  @override
  void dispose() {
    final ws = widget.editorState.espacioTrabajo;
    if (ws != null && ws.accionesEditor != null) {
      final actual = ws.accionesEditor!;
      ws.accionesEditor = AccionesEditorIde(
        deshacer: actual.deshacer,
        rehacer: actual.rehacer,
        cortar: actual.cortar,
        copiar: actual.copiar,
        pegar: actual.pegar,
        seleccionarTodo: actual.seleccionarTodo,
        alternarComentario: actual.alternarComentario,
        aumentarSangria: actual.aumentarSangria,
        disminuirSangria: actual.disminuirSangria,
        autoFormato: actual.autoFormato,
        abrirBuscarReemplazar: actual.abrirBuscarReemplazar,
        irALinea: actual.irALinea,
        abrirIrALinea: null,
      );
    }
    _scrollControllerTexto.removeListener(_sincronizarScrollLineas);
    _scrollControllerTexto.dispose();
    _scrollControllerLineas.dispose();
    super.dispose();
  }

  Widget _botonCompacto({
    required IconData icono,
    required Color color,
    required String tooltip,
    required VoidCallback? onPressed,
    double size = 16,
  }) {
    return IconButton(
      icon: Icon(icono, size: size, color: color),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(28, 28),
        padding: EdgeInsets.zero,
      ),
    );
  }

  Future<void> _abrirDialogoIrALinea() async {
    final linea = await DialogoIrALinea.mostrar(
      context,
      totalLineas: widget.editorState.totalLineas,
      lineaActual: widget.editorState.lineaActual,
    );
    if (linea != null) {
      widget.editorState.editManager.goToLine(linea);
    }
  }

  void _abrirDialogoReemplazarArchivos() {
    DialogoReemplazarArchivos.mostrar(
      context,
      api: widget.api,
      terminoInicial: widget.editorState.searchManager.terminoBusqueda,
      directorio: widget.editorState.espacioTrabajo?.rutaProyecto,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    return ListenableBuilder(
      listenable: widget.editorState,
      builder: (context, _) {
        final state = widget.editorState;
        final sm = state.searchManager;
        final em = state.editManager;
        final int totalLineas = state.totalLineas;
        final diagnosticos = state.diagnosticosPorLinea;
        final ws = state.espacioTrabajo;
        final int zoomPct = (state.tamanioFuente / 14.0 * 100).toInt();
        final String targetLabel =
            ws?.targetIdfSeleccionado.toUpperCase() ?? 'ESP32-S3';

        return EditorShortcutWrapper(
          editorState: state,
          onGoToLineRequested: _abrirDialogoIrALinea,
          onReplaceInFilesRequested: _abrirDialogoReemplazarArchivos,
          api: widget.api,
          child: Container(
            color: tokens.lienzo,
            child: Column(
              children: [
                Container(
                  color: tokens.superficie,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (widget.mostrarMenuLocal) ...[
                          MenuEditWidget(
                            editorState: state,
                            onGoToLineRequested: _abrirDialogoIrALinea,
                            onReplaceInFilesRequested:
                                _abrirDialogoReemplazarArchivos,
                            api: widget.api,
                          ),
                          VerticalDivider(
                            width: 12,
                            indent: 6,
                            endIndent: 6,
                            color: tokens.bordeControl,
                          ),
                        ],
                        if (ws != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.superficieElevada,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: tokens.bordeControl.withOpacity(0.5),
                              ),
                            ),
                            child: Text(
                              '${ws.nombreArchivoActual}'
                              '${ws.tieneCambiosSinGuardar ? " •" : ""}',
                              style: TemaIde.estiloTabular(
                                fontSize: 11,
                                color: tokens.textoPrimario,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        _botonCompacto(
                          icono: Icons.undo,
                          color: em.canUndo()
                              ? tokens.textoPrimario
                              : tokens.textoSecundario.withOpacity(0.4),
                          tooltip: 'Deshacer (Ctrl+Z)',
                          onPressed: em.canUndo() ? em.undo : null,
                        ),
                        _botonCompacto(
                          icono: Icons.redo,
                          color: em.canRedo()
                              ? tokens.textoPrimario
                              : tokens.textoSecundario.withOpacity(0.4),
                          tooltip: 'Rehacer (Ctrl+Y)',
                          onPressed: em.canRedo() ? em.redo : null,
                        ),
                        if (widget.mostrarMenuLocal) ...[
                          _botonCompacto(
                            icono: Icons.content_cut,
                            color: tokens.textoPrimario,
                            tooltip: 'Cortar (Ctrl+X)',
                            onPressed: em.cut,
                          ),
                          _botonCompacto(
                            icono: Icons.content_copy,
                            color: tokens.textoPrimario,
                            tooltip: 'Copiar (Ctrl+C)',
                            onPressed: em.copy,
                          ),
                          _botonCompacto(
                            icono: Icons.content_paste,
                            color: tokens.textoPrimario,
                            tooltip: 'Pegar (Ctrl+V)',
                            onPressed: em.paste,
                          ),
                          VerticalDivider(
                            width: 12,
                            indent: 6,
                            endIndent: 6,
                            color: tokens.bordeControl,
                          ),
                          _botonCompacto(
                            icono: Icons.comment,
                            color: tokens.textoPrimario,
                            tooltip: 'Comentar / Descomentar (Ctrl+/)',
                            onPressed: em.toggleComment,
                          ),
                          _botonCompacto(
                            icono: Icons.format_indent_increase,
                            color: tokens.textoPrimario,
                            tooltip: 'Aumentar sangría (Ctrl+])',
                            onPressed: em.increaseIndent,
                          ),
                          _botonCompacto(
                            icono: Icons.format_indent_decrease,
                            color: tokens.textoPrimario,
                            tooltip: 'Disminuir sangría (Ctrl+[)',
                            onPressed: em.decreaseIndent,
                          ),
                        ],
                        _botonCompacto(
                          icono: Icons.format_align_left,
                          color: tokens.exito,
                          tooltip: 'Formato automático (Shift+Alt+F)',
                          onPressed: em.autoFormatLocal,
                        ),
                        VerticalDivider(
                          width: 12,
                          indent: 6,
                          endIndent: 6,
                          color: tokens.bordeControl,
                        ),
                        _botonCompacto(
                          icono: Icons.search,
                          color: tokens.textoPrimario,
                          tooltip: 'Buscar / Reemplazar (Ctrl+F)',
                          onPressed: () => sm.setBarraVisible(!sm.barraVisible),
                        ),
                        if (widget.mostrarMenuLocal)
                          _botonCompacto(
                            icono: Icons.arrow_forward,
                            color: tokens.textoPrimario,
                            tooltip: 'Ir a línea... (Ctrl+G)',
                            onPressed: _abrirDialogoIrALinea,
                          ),
                        const SizedBox(width: 8),
                        _botonCompacto(
                          icono: Icons.remove,
                          size: 14,
                          color: state.tamanioFuente > EditorState.tamanioMinimo
                              ? tokens.textoPrimario
                              : tokens.textoSecundario.withOpacity(0.45),
                          tooltip: 'Reducir tamaño de fuente (Ctrl+-)',
                          onPressed: state.tamanioFuente >
                                  EditorState.tamanioMinimo
                              ? () => state.decreaseFontSize(api: widget.api)
                              : null,
                        ),
                        Text(
                          '${state.tamanioFuente.toInt()} pt',
                          style: TemaIde.estiloTabular(
                            fontSize: 11,
                            color: tokens.textoSecundario,
                          ),
                        ),
                        _botonCompacto(
                          icono: Icons.add,
                          size: 14,
                          color: state.tamanioFuente < EditorState.tamanioMaximo
                              ? tokens.textoPrimario
                              : tokens.textoSecundario.withOpacity(0.45),
                          tooltip: 'Aumentar tamaño de fuente (Ctrl++)',
                          onPressed: state.tamanioFuente <
                                  EditorState.tamanioMaximo
                              ? () => state.increaseFontSize(api: widget.api)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: tokens.bordeControl),
                Expanded(
                  child: Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 54,
                            color: tokens.superficie,
                            child: ListView.builder(
                              controller: _scrollControllerLineas,
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: totalLineas,
                              itemBuilder: (context, index) {
                                final int numLinea = index + 1;
                                final bool esLineaActiva =
                                    numLinea == state.lineaActual;
                                final diag = diagnosticos[numLinea];

                                return Tooltip(
                                  message: diag?.mensaje ?? '',
                                  child: Container(
                                    height: state.tamanioFuente * 1.5,
                                    color: diag != null
                                        ? (diag.severidad == 'warning'
                                            ? tokens.advertencia
                                                .withOpacity(0.18)
                                            : tokens.error.withOpacity(0.22))
                                        : null,
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(
                                      left: 4,
                                      right: 8,
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (diag != null)
                                          Icon(
                                            diag.severidad == 'warning'
                                                ? Icons.warning_amber
                                                : Icons.error,
                                            size: 10,
                                            color: diag.severidad == 'warning'
                                                ? tokens.advertencia
                                                : tokens.error,
                                          ),
                                        if (diag != null)
                                          const SizedBox(width: 2),
                                        Text(
                                          '$numLinea',
                                          style: TemaIde.estiloTabular(
                                            color: esLineaActiva
                                                ? tokens.primario
                                                : tokens.textoSecundario,
                                            fontSize:
                                                state.tamanioFuente * 0.85,
                                            fontWeight: esLineaActiva
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: tokens.bordeControl,
                          ),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                return SingleChildScrollView(
                                  controller: _scrollControllerTexto,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minWidth: constraints.maxWidth > 20
                                            ? constraints.maxWidth - 20
                                            : 200,
                                      ),
                                      child: IntrinsicWidth(
                                        child: TextField(
                                          key: const Key('editor_campo_codigo'),
                                          controller: state.controller,
                                          onChanged:
                                              state.notificarEscrituraUsuario,
                                          maxLines: null,
                                          keyboardType: TextInputType.multiline,
                                          cursorColor: tokens.primario,
                                          style: TemaIde.estiloTabular(
                                            fontSize: state.tamanioFuente,
                                            color: tokens.sintaxisTexto,
                                          ).copyWith(height: 1.5),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: false,
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      if (sm.barraVisible)
                        Positioned(
                          top: 0,
                          right: 12,
                          child: FindReplaceBar(searchManager: sm),
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: tokens.bordeControl),
                Container(
                  color: tokens.superficieElevada,
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          'Ln ${state.lineaActual}, Col ${state.columnaActual}',
                          style: TemaIde.estiloTabular(
                            fontSize: 11,
                            color: tokens.textoPrimario,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${state.totalCaracteres} caracteres',
                          style: TemaIde.estiloTabular(
                            fontSize: 11,
                            color: tokens.textoSecundario,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Espacios: ${em.tamanoTabulacion}',
                          style: TemaIde.estiloTabular(
                            fontSize: 11,
                            color: tokens.textoSecundario,
                          ),
                        ),
                        if (diagnosticos.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Text(
                            'Diagnósticos: ${diagnosticos.length}',
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(width: 24),
                        Text(
                          'Zoom: $zoomPct%',
                          style: TemaIde.estiloTabular(
                            fontSize: 11,
                            color: tokens.textoSecundario,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'UTF-8',
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.textoSecundario,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'C/C++ ($targetLabel)',
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.primario,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
