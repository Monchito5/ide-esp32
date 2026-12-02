// Archivo: modules/editor/frontend/lib/ui/componentes/menu_edit_widget.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';
import '../../nucleo/editor_state.dart';
import '../../servicios/api_editor.dart';

/// Menu desplegable "Edit" conforme a la seccion 11 del documento Equipo Rojo.
class MenuEditWidget extends StatelessWidget {
  const MenuEditWidget({
    super.key,
    required this.editorState,
    required this.onGoToLineRequested,
    required this.onReplaceInFilesRequested,
    this.api,
  });

  final EditorState editorState;
  final VoidCallback onGoToLineRequested;
  final VoidCallback onReplaceInFilesRequested;
  final ApiEditor? api;

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);

    return PopupMenuButton<String>(
      tooltip: 'Menú Editar',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          'Editar',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: tokens.textoPrimario,
          ),
        ),
      ),
      onSelected: (accion) async {
        final em = editorState.editManager;
        final sm = editorState.searchManager;

        switch (accion) {
          case 'undo':
            em.undo();
            break;
          case 'redo':
            em.redo();
            break;
          case 'cut':
            await em.cut();
            break;
          case 'copy':
            await em.copy();
            break;
          case 'paste':
            await em.paste();
            break;
          case 'selectAll':
            em.selectAll();
            break;
          case 'goToLine':
            onGoToLineRequested();
            break;
          case 'copyForForum':
            await em.copyForForum();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Código copiado en formato Markdown para foro.',
                  ),
                  duration: Duration(seconds: 2),
                ),
              );
            }
            break;
          case 'comment':
            em.toggleComment();
            break;
          case 'increaseIndent':
            em.increaseIndent();
            break;
          case 'decreaseIndent':
            em.decreaseIndent();
            break;
          case 'autoFormat':
            em.autoFormatLocal();
            break;
          case 'find':
            sm.setBarraVisible(true);
            break;
          case 'findNext':
            sm.findNext();
            break;
          case 'findPrevious':
            sm.findPrevious();
            break;
          case 'useSelectionForFind':
            sm.useSelectionForFind();
            break;
          case 'replaceInFiles':
            onReplaceInFilesRequested();
            break;
          case 'increaseFontSize':
            editorState.increaseFontSize(api: api);
            break;
          case 'decreaseFontSize':
            editorState.decreaseFontSize(api: api);
            break;
        }
      },
      itemBuilder: (context) => [
        _item(tokens, 'undo', 'Deshacer (Undo)', 'Ctrl+Z', Icons.undo),
        _item(tokens, 'redo', 'Rehacer (Redo)', 'Ctrl+Y', Icons.redo),
        const PopupMenuDivider(),
        _item(tokens, 'cut', 'Cortar (Cut)', 'Ctrl+X', Icons.content_cut),
        _item(tokens, 'copy', 'Copiar (Copy)', 'Ctrl+C', Icons.content_copy),
        _item(tokens, 'paste', 'Pegar (Paste)', 'Ctrl+V', Icons.content_paste),
        _item(
          tokens,
          'selectAll',
          'Seleccionar todo',
          'Ctrl+A',
          Icons.select_all,
        ),
        _item(
          tokens,
          'goToLine',
          'Ir a la línea...',
          'Ctrl+G',
          Icons.arrow_forward,
        ),
        _item(
          tokens,
          'copyForForum',
          'Copiar para foro (Markdown)',
          'Ctrl+Shift+C',
          Icons.forum,
        ),
        const PopupMenuDivider(),
        _item(
          tokens,
          'comment',
          'Comentar / Descomentar',
          'Ctrl+/',
          Icons.comment,
        ),
        _item(
          tokens,
          'increaseIndent',
          'Aumentar sangría',
          'Ctrl+]',
          Icons.format_indent_increase,
        ),
        _item(
          tokens,
          'decreaseIndent',
          'Disminuir sangría',
          'Ctrl+[',
          Icons.format_indent_decrease,
        ),
        _item(
          tokens,
          'autoFormat',
          'Formato automático (Auto Format)',
          'Shift+Alt+F',
          Icons.format_align_left,
        ),
        const PopupMenuDivider(),
        _item(tokens, 'find', 'Buscar (Find)', 'Ctrl+F', Icons.search),
        _item(
          tokens,
          'findNext',
          'Buscar siguiente',
          'F3',
          Icons.arrow_downward,
        ),
        _item(
          tokens,
          'findPrevious',
          'Buscar anterior',
          'Shift+F3',
          Icons.arrow_upward,
        ),
        _item(
          tokens,
          'useSelectionForFind',
          'Usar selección para buscar',
          'Ctrl+E',
          Icons.find_in_page,
        ),
        _item(
          tokens,
          'replaceInFiles',
          'Reemplazar en archivos...',
          'Ctrl+Shift+F',
          Icons.find_replace,
        ),
        const PopupMenuDivider(),
        _item(
          tokens,
          'increaseFontSize',
          'Aumentar tamaño de fuente',
          'Ctrl++',
          Icons.zoom_in,
        ),
        _item(
          tokens,
          'decreaseFontSize',
          'Disminuir tamaño de fuente',
          'Ctrl+-',
          Icons.zoom_out,
        ),
      ],
    );
  }

  PopupMenuItem<String> _item(
    TokensIde tokens,
    String valor,
    String titulo,
    String atajo,
    IconData icono,
  ) {
    return PopupMenuItem<String>(
      value: valor,
      height: 32,
      child: Row(
        children: [
          Icon(icono, size: 16, color: tokens.textoSecundario),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              titulo,
              style: TextStyle(fontSize: 12, color: tokens.textoPrimario),
            ),
          ),
          if (atajo.isNotEmpty)
            Text(
              atajo,
              style: TextStyle(fontSize: 11, color: tokens.textoSecundario),
            ),
        ],
      ),
    );
  }
}
