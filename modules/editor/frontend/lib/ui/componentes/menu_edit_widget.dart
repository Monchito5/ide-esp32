// Archivo: modules/editor/frontend/lib/ui/componentes/menu_edit_widget.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../../nucleo/editor_state.dart';
import '../../servicios/api_editor.dart';

/// Menu desplegable "Editar" del modulo Editor.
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
      itemBuilder: (context) {
        final tokensMenu = TokensIde.of(context);
        return [
          _item(tokensMenu, 'undo', 'Deshacer (Undo)', 'Ctrl+Z', Icons.undo),
          _item(tokensMenu, 'redo', 'Rehacer (Redo)', 'Ctrl+Y', Icons.redo),
          const PopupMenuDivider(),
          _item(tokensMenu, 'cut', 'Cortar (Cut)', 'Ctrl+X', Icons.content_cut),
          _item(
            tokensMenu,
            'copy',
            'Copiar (Copy)',
            'Ctrl+C',
            Icons.content_copy,
          ),
          _item(
            tokensMenu,
            'paste',
            'Pegar (Paste)',
            'Ctrl+V',
            Icons.content_paste,
          ),
          _item(
            tokensMenu,
            'selectAll',
            'Seleccionar todo',
            'Ctrl+A',
            Icons.select_all,
          ),
          _item(
            tokensMenu,
            'goToLine',
            'Ir a la línea...',
            'Ctrl+G',
            Icons.arrow_forward,
          ),
          _item(
            tokensMenu,
            'copyForForum',
            'Copiar para foro (Markdown)',
            'Ctrl+Shift+C',
            Icons.forum,
          ),
          const PopupMenuDivider(),
          _item(
            tokensMenu,
            'comment',
            'Comentar / Descomentar',
            'Ctrl+/',
            Icons.comment,
          ),
          _item(
            tokensMenu,
            'increaseIndent',
            'Aumentar sangría',
            'Ctrl+]',
            Icons.format_indent_increase,
          ),
          _item(
            tokensMenu,
            'decreaseIndent',
            'Disminuir sangría',
            'Ctrl+[',
            Icons.format_indent_decrease,
          ),
          _item(
            tokensMenu,
            'autoFormat',
            'Formato automático (Auto Format)',
            'Shift+Alt+F',
            Icons.format_align_left,
          ),
          const PopupMenuDivider(),
          _item(tokensMenu, 'find', 'Buscar (Find)', 'Ctrl+F', Icons.search),
          _item(
            tokensMenu,
            'findNext',
            'Buscar siguiente',
            'F3',
            Icons.arrow_downward,
          ),
          _item(
            tokensMenu,
            'findPrevious',
            'Buscar anterior',
            'Shift+F3',
            Icons.arrow_upward,
          ),
          _item(
            tokensMenu,
            'useSelectionForFind',
            'Usar selección para buscar',
            'Ctrl+E',
            Icons.find_in_page,
          ),
          _item(
            tokensMenu,
            'replaceInFiles',
            'Reemplazar en archivos...',
            'Ctrl+Shift+F',
            Icons.find_replace,
          ),
          const PopupMenuDivider(),
          _item(
            tokensMenu,
            'increaseFontSize',
            'Aumentar tamaño de fuente',
            'Ctrl++',
            Icons.zoom_in,
          ),
          _item(
            tokensMenu,
            'decreaseFontSize',
            'Disminuir tamaño de fuente',
            'Ctrl+-',
            Icons.zoom_out,
          ),
        ];
      },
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
          Icon(icono, size: 16, color: tokens.primario),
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
