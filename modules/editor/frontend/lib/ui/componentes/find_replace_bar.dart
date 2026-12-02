// Archivo: modules/editor/frontend/lib/ui/componentes/find_replace_bar.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../../nucleo/search_manager.dart';

/// Barra flotante de busqueda y reemplazo (Find & Replace).
class FindReplaceBar extends StatefulWidget {
  const FindReplaceBar({
    super.key,
    required this.searchManager,
  });

  final SearchManager searchManager;

  @override
  State<FindReplaceBar> createState() => _FindReplaceBarState();
}

class _FindReplaceBarState extends State<FindReplaceBar> {
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  bool _mostrarReemplazo = false;

  @override
  void initState() {
    super.initState();
    _findController.text = widget.searchManager.terminoBusqueda;
    _replaceController.text = widget.searchManager.terminoReemplazo;
  }

  @override
  void didUpdateWidget(covariant FindReplaceBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchManager.terminoBusqueda != _findController.text) {
      _findController.text = widget.searchManager.terminoBusqueda;
    }
  }

  @override
  void dispose() {
    _findController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sm = widget.searchManager;
    final tokens = TokensIde.of(context);

    return ListenableBuilder(
      listenable: sm,
      builder: (context, _) {
        if (sm.terminoBusqueda != _findController.text) {
          _findController.text = sm.terminoBusqueda;
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            margin: const EdgeInsets.only(top: 8, right: 16),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.superficieElevada,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
              border: Border.all(color: tokens.bordeControl),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        _mostrarReemplazo
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_right,
                        color: tokens.textoSecundario,
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Alternar reemplazo',
                      onPressed: () {
                        setState(() => _mostrarReemplazo = !_mostrarReemplazo);
                      },
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 28,
                        child: TextField(
                          key: const Key('editor_campo_buscar'),
                          controller: _findController,
                          style: TextStyle(
                            color: tokens.textoPrimario,
                            fontSize: 12,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Buscar (Find)...',
                            hintStyle: TextStyle(
                              color: tokens.textoSecundario,
                              fontSize: 12,
                            ),
                            filled: true,
                            fillColor: tokens.fondo,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 0,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(3),
                              borderSide: BorderSide(
                                color: tokens.bordeControl,
                              ),
                            ),
                          ),
                          onChanged: (val) => sm.buscar(val),
                          onSubmitted: (_) => sm.findNext(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      sm.terminoBusqueda.isEmpty
                          ? ''
                          : (sm.totalCoincidencias > 0
                              ? '${sm.indiceActual + 1} de '
                                  '${sm.totalCoincidencias}'
                              : 'Sin resultados'),
                      style: TextStyle(
                        color: sm.totalCoincidencias > 0
                            ? tokens.textoSecundario
                            : tokens.advertencia,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(
                        Icons.text_format,
                        size: 16,
                        color: sm.sensibleMayusculas
                            ? tokens.primario
                            : tokens.textoSecundario,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Coincidir mayúsculas / minúsculas',
                      onPressed: () {
                        sm.setSensibleMayusculas(!sm.sensibleMayusculas);
                      },
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.space_bar,
                        size: 16,
                        color: sm.palabraCompleta
                            ? tokens.primario
                            : tokens.textoSecundario,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Solo palabras completas',
                      onPressed: () {
                        sm.setPalabraCompleta(!sm.palabraCompleta);
                      },
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.arrow_upward,
                        size: 16,
                        color: tokens.textoPrimario,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Coincidencia anterior (Shift+F3)',
                      onPressed: sm.findPrevious,
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.arrow_downward,
                        size: 16,
                        color: tokens.textoPrimario,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Siguiente coincidencia (F3)',
                      onPressed: sm.findNext,
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        size: 16,
                        color: tokens.textoSecundario,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      tooltip: 'Cerrar (Esc)',
                      onPressed: () => sm.setBarraVisible(false),
                    ),
                  ],
                ),
                if (_mostrarReemplazo) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const SizedBox(width: 24),
                      Expanded(
                        child: SizedBox(
                          height: 28,
                          child: TextField(
                            controller: _replaceController,
                            style: TextStyle(
                              color: tokens.textoPrimario,
                              fontSize: 12,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Reemplazar por...',
                              hintStyle: TextStyle(
                                color: tokens.textoSecundario,
                                fontSize: 12,
                              ),
                              filled: true,
                              fillColor: tokens.fondo,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 0,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(3),
                                borderSide: BorderSide(
                                  color: tokens.bordeControl,
                                ),
                              ),
                            ),
                            onChanged: (val) => sm.setTerminoReemplazo(val),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: () => sm.replace(_replaceController.text),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(60, 26),
                        ),
                        child: const Text(
                          'Reemplazar',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () => sm.replaceAll(_replaceController.text),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(60, 26),
                        ),
                        child: const Text(
                          'Todo',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
