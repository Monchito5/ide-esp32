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

/// Vista principal del modulo de edicion de codigo (Equipo Rojo).
///
/// Integra la barra de menus, atajos, resaltado de sintaxis, busqueda/reemplazo
/// y soporte completo de temas TokensIde para Arduino IDE 2.3.10 / ESP-IDF.
class VistaEditor extends StatefulWidget {
  const VistaEditor({
    super.key,
    required this.editorState,
    required this.api,
    this.cargarConfiguracionInicial = true,
  });

  final EditorState editorState;
  final ApiEditor api;
  final bool cargarConfiguracionInicial;

  @override
  State<VistaEditor> createState() => _VistaEditorState();
}

class _VistaEditorState extends State<VistaEditor> {
  final ScrollController _scrollControllerTexto = ScrollController();
  final ScrollController _scrollControllerLineas = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollControllerTexto.addListener(() {
      if (_scrollControllerLineas.hasClients &&
          _scrollControllerLineas.offset != _scrollControllerTexto.offset) {
        _scrollControllerLineas.jumpTo(_scrollControllerTexto.offset);
      }
    });
    if (widget.cargarConfiguracionInicial) {
      widget.editorState.cargarConfiguracion(widget.api);
    }
  }

  @override
  void dispose() {
    _scrollControllerTexto.dispose();
    _scrollControllerLineas.dispose();
    super.dispose();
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

        return EditorShortcutWrapper(
          editorState: state,
          onGoToLineRequested: _abrirDialogoIrALinea,
          onReplaceInFilesRequested: _abrirDialogoReemplazarArchivos,
          api: widget.api,
          child: Scaffold(
            backgroundColor: tokens.lienzo,
            body: Column(
              children: [
                Container(
                  color: tokens.superficieElevada,
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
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
                      IconButton(
                        icon: Icon(
                          Icons.undo,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Deshacer (Ctrl+Z)',
                        onPressed: em.canUndo() ? em.undo : null,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.redo,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Rehacer (Ctrl+Y)',
                        onPressed: em.canRedo() ? em.redo : null,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.content_cut,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Cortar (Ctrl+X)',
                        onPressed: em.cut,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.content_copy,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Copiar (Ctrl+C)',
                        onPressed: em.copy,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.content_paste,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Pegar (Ctrl+V)',
                        onPressed: em.paste,
                      ),
                      VerticalDivider(
                        width: 12,
                        indent: 6,
                        endIndent: 6,
                        color: tokens.bordeControl,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.comment,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Comentar / Descomentar (Ctrl+/)',
                        onPressed: em.toggleComment,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.format_indent_increase,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Aumentar sangría (Ctrl+])',
                        onPressed: em.increaseIndent,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.format_indent_decrease,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Disminuir sangría (Ctrl+[)',
                        onPressed: em.decreaseIndent,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.format_align_left,
                          size: 16,
                          color: tokens.exito,
                        ),
                        tooltip: 'Formato automático (Shift+Alt+F)',
                        onPressed: em.autoFormatLocal,
                      ),
                      VerticalDivider(
                        width: 12,
                        indent: 6,
                        endIndent: 6,
                        color: tokens.bordeControl,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.search,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Buscar / Reemplazar (Ctrl+F)',
                        onPressed: () => sm.setBarraVisible(!sm.barraVisible),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.arrow_forward,
                          size: 16,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Ir a línea... (Ctrl+G)',
                        onPressed: _abrirDialogoIrALinea,
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(
                          Icons.remove,
                          size: 14,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Reducir tamaño de fuente (Ctrl+-)',
                        onPressed: () =>
                            state.decreaseFontSize(api: widget.api),
                      ),
                      Text(
                        '${state.tamanioFuente.toInt()} pt',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textoPrimario,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.add,
                          size: 14,
                          color: tokens.textoPrimario,
                        ),
                        tooltip: 'Aumentar tamaño de fuente (Ctrl++)',
                        onPressed: () =>
                            state.increaseFontSize(api: widget.api),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: tokens.bordeControl,
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 46,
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

                                return Container(
                                  height: state.tamanioFuente * 1.5,
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Text(
                                    '$numLinea',
                                    style: TextStyle(
                                      color: esLineaActiva
                                          ? tokens.textoPrimario
                                          : tokens.textoSecundario,
                                      fontSize: state.tamanioFuente * 0.85,
                                      fontFamily: 'monospace',
                                      fontWeight: esLineaActiva
                                          ? FontWeight.bold
                                          : FontWeight.normal,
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
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: state.tamanioFuente,
                                            height: 1.5,
                                            color: tokens.textoPrimario,
                                          ),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            border: InputBorder.none,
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
                Divider(
                  height: 1,
                  thickness: 1,
                  color: tokens.bordeControl,
                ),
                Container(
                  color: tokens.superficie,
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Text(
                        'Ln ${state.lineaActual}, Col ${state.columnaActual}',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textoPrimario,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${state.totalCaracteres} caracteres',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textoSecundario,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Espacios: ${em.tamanoTabulacion}',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textoSecundario,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Zoom: ${(state.tamanioFuente / 14.0 * 100).toInt()}%',
                        style: TextStyle(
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
                        'C/C++ (ESP32-S3)',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.primario,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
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
