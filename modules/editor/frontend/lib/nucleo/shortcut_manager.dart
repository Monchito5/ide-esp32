// Archivo: modules/editor/frontend/lib/nucleo/shortcut_manager.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../servicios/api_editor.dart';
import 'editor_state.dart';

/// Intentos para acciones del editor.
class DeshacerIntent extends Intent {
  const DeshacerIntent();
}

class RehacerIntent extends Intent {
  const RehacerIntent();
}

class CortarIntent extends Intent {
  const CortarIntent();
}

class CopiarIntent extends Intent {
  const CopiarIntent();
}

class CopiarParaForoIntent extends Intent {
  const CopiarParaForoIntent();
}

class PegarIntent extends Intent {
  const PegarIntent();
}

class SeleccionarTodoIntent extends Intent {
  const SeleccionarTodoIntent();
}

class BuscarIntent extends Intent {
  const BuscarIntent();
}

class UsarSeleccionBuscarIntent extends Intent {
  const UsarSeleccionBuscarIntent();
}

class ReemplazarArchivosIntent extends Intent {
  const ReemplazarArchivosIntent();
}

class CerrarBusquedaIntent extends Intent {
  const CerrarBusquedaIntent();
}

class BuscarSiguienteIntent extends Intent {
  const BuscarSiguienteIntent();
}

class BuscarAnteriorIntent extends Intent {
  const BuscarAnteriorIntent();
}

class IrALineaIntent extends Intent {
  const IrALineaIntent();
}

class ComentarIntent extends Intent {
  const ComentarIntent();
}

class AumentarSangriaIntent extends Intent {
  const AumentarSangriaIntent();
}

class DisminuirSangriaIntent extends Intent {
  const DisminuirSangriaIntent();
}

class FormatearIntent extends Intent {
  const FormatearIntent();
}

class AumentarFuenteIntent extends Intent {
  const AumentarFuenteIntent();
}

class DisminuirFuenteIntent extends Intent {
  const DisminuirFuenteIntent();
}

/// Envoltorio que vincula atajos de teclado con las operaciones del editor.
///
/// Responsabilidad asignada a Dev C (Nathaniel).
/// Garantiza REQ-020 (Shortcuts) y REQ-021 (Consistencia menu/atajo).
class EditorShortcutWrapper extends StatelessWidget {
  const EditorShortcutWrapper({
    super.key,
    required this.editorState,
    required this.onGoToLineRequested,
    this.onReplaceInFilesRequested,
    this.api,
    required this.child,
  });

  final EditorState editorState;
  final VoidCallback onGoToLineRequested;
  final VoidCallback? onReplaceInFilesRequested;
  final ApiEditor? api;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final em = editorState.editManager;
    final sm = editorState.searchManager;

    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
        ): const DeshacerIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyY,
          control: true,
        ): const RehacerIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): const RehacerIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyX,
          control: true,
        ): const CortarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyC,
          control: true,
        ): const CopiarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyC,
          control: true,
          shift: true,
        ): const CopiarParaForoIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          control: true,
        ): const PegarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyA,
          control: true,
        ): const SeleccionarTodoIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          control: true,
        ): const BuscarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyE,
          control: true,
        ): const UsarSeleccionBuscarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          control: true,
          shift: true,
        ): const ReemplazarArchivosIntent(),
        const SingleActivator(
          LogicalKeyboardKey.escape,
        ): const CerrarBusquedaIntent(),
        const SingleActivator(
          LogicalKeyboardKey.f3,
        ): const BuscarSiguienteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.f3,
          shift: true,
        ): const BuscarAnteriorIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyG,
          control: true,
        ): const IrALineaIntent(),
        const SingleActivator(
          LogicalKeyboardKey.slash,
          control: true,
        ): const ComentarIntent(),
        const SingleActivator(
          LogicalKeyboardKey.bracketRight,
          control: true,
        ): const AumentarSangriaIntent(),
        const SingleActivator(
          LogicalKeyboardKey.bracketLeft,
          control: true,
        ): const DisminuirSangriaIntent(),
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          alt: true,
          shift: true,
        ): const FormatearIntent(),
        const SingleActivator(
          LogicalKeyboardKey.equal,
          control: true,
        ): const AumentarFuenteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.equal,
          control: true,
          shift: true,
        ): const AumentarFuenteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.add,
          control: true,
        ): const AumentarFuenteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.numpadAdd,
          control: true,
        ): const AumentarFuenteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.minus,
          control: true,
        ): const DisminuirFuenteIntent(),
        const SingleActivator(
          LogicalKeyboardKey.numpadSubtract,
          control: true,
        ): const DisminuirFuenteIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          DeshacerIntent: CallbackAction<DeshacerIntent>(
            onInvoke: (_) => em.undo(),
          ),
          RehacerIntent: CallbackAction<RehacerIntent>(
            onInvoke: (_) => em.redo(),
          ),
          CortarIntent: CallbackAction<CortarIntent>(
            onInvoke: (_) => em.cut(),
          ),
          CopiarIntent: CallbackAction<CopiarIntent>(
            onInvoke: (_) => em.copy(),
          ),
          CopiarParaForoIntent: CallbackAction<CopiarParaForoIntent>(
            onInvoke: (_) => em.copyForForum(),
          ),
          PegarIntent: CallbackAction<PegarIntent>(
            onInvoke: (_) => em.paste(),
          ),
          SeleccionarTodoIntent: CallbackAction<SeleccionarTodoIntent>(
            onInvoke: (_) => em.selectAll(),
          ),
          BuscarIntent: CallbackAction<BuscarIntent>(
            onInvoke: (_) => sm.setBarraVisible(true),
          ),
          UsarSeleccionBuscarIntent: CallbackAction<UsarSeleccionBuscarIntent>(
            onInvoke: (_) => sm.useSelectionForFind(),
          ),
          ReemplazarArchivosIntent: CallbackAction<ReemplazarArchivosIntent>(
            onInvoke: (_) => onReplaceInFilesRequested?.call(),
          ),
          CerrarBusquedaIntent: CallbackAction<CerrarBusquedaIntent>(
            onInvoke: (_) {
              if (sm.barraVisible) {
                sm.setBarraVisible(false);
              }
              return null;
            },
          ),
          BuscarSiguienteIntent: CallbackAction<BuscarSiguienteIntent>(
            onInvoke: (_) => sm.findNext(),
          ),
          BuscarAnteriorIntent: CallbackAction<BuscarAnteriorIntent>(
            onInvoke: (_) => sm.findPrevious(),
          ),
          IrALineaIntent: CallbackAction<IrALineaIntent>(
            onInvoke: (_) => onGoToLineRequested(),
          ),
          ComentarIntent: CallbackAction<ComentarIntent>(
            onInvoke: (_) => em.toggleComment(),
          ),
          AumentarSangriaIntent: CallbackAction<AumentarSangriaIntent>(
            onInvoke: (_) => em.increaseIndent(),
          ),
          DisminuirSangriaIntent: CallbackAction<DisminuirSangriaIntent>(
            onInvoke: (_) => em.decreaseIndent(),
          ),
          FormatearIntent: CallbackAction<FormatearIntent>(
            onInvoke: (_) => em.autoFormatLocal(),
          ),
          AumentarFuenteIntent: CallbackAction<AumentarFuenteIntent>(
            onInvoke: (_) => editorState.increaseFontSize(api: api),
          ),
          DisminuirFuenteIntent: CallbackAction<DisminuirFuenteIntent>(
            onInvoke: (_) => editorState.decreaseFontSize(api: api),
          ),
        },
        child: child,
      ),
    );
  }
}
