#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shobjidl.h>
#include <windows.h>

#include <cctype>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

template <typename T>
struct ComGuard {
  T* ptr = nullptr;
  ~ComGuard() {
    if (ptr != nullptr) {
      ptr->Release();
      ptr = nullptr;
    }
  }
};

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return L"";
  }
  const int needed = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) {
    return L"";
  }
  std::wstring wide(static_cast<size_t>(needed), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), needed);
  return wide;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) {
    return "";
  }
  const int needed = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0,
      nullptr, nullptr);
  if (needed <= 0) {
    return "";
  }
  std::string utf8(static_cast<size_t>(needed), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        utf8.data(), needed, nullptr, nullptr);
  return utf8;
}

std::string LeerArgumentoTexto(const flutter::EncodableValue* args,
                               const char* clave) {
  if (args == nullptr) {
    return "";
  }
  const auto* mapa = std::get_if<flutter::EncodableMap>(args);
  if (mapa == nullptr) {
    return "";
  }
  const auto it = mapa->find(flutter::EncodableValue(clave));
  if (it == mapa->end()) {
    return "";
  }
  const auto* texto = std::get_if<std::string>(&it->second);
  return texto != nullptr ? *texto : "";
}

void EstablecerCarpetaInicial(IFileDialog* dialog,
                              const std::string& directorio_utf8) {
  if (dialog == nullptr || directorio_utf8.empty()) {
    return;
  }
  const std::wstring dir_wide = Utf8ToWide(directorio_utf8);
  if (dir_wide.empty()) {
    return;
  }
  ComGuard<IShellItem> carpeta;
  if (SUCCEEDED(::SHCreateItemFromParsingName(dir_wide.c_str(), nullptr,
                                              IID_PPV_ARGS(&carpeta.ptr))) &&
      carpeta.ptr != nullptr) {
    dialog->SetFolder(carpeta.ptr);
  }
}

bool TerminaConInsensitivo(const std::string& texto, const char* sufijo) {
  const std::string s(sufijo);
  if (texto.size() < s.size()) {
    return false;
  }
  const size_t offset = texto.size() - s.size();
  for (size_t i = 0; i < s.size(); ++i) {
    const unsigned char a = static_cast<unsigned char>(texto[offset + i]);
    const unsigned char b = static_cast<unsigned char>(s[i]);
    if (std::tolower(a) != std::tolower(b)) {
      return false;
    }
  }
  return true;
}

flutter::EncodableMap RespuestaCancelada() {
  return flutter::EncodableMap{
      {flutter::EncodableValue("cancelado"), flutter::EncodableValue(true)},
  };
}

flutter::EncodableMap RespuestaRutaSeleccionada(const std::string& ruta) {
  return flutter::EncodableMap{
      {flutter::EncodableValue("cancelado"), flutter::EncodableValue(false)},
      {flutter::EncodableValue("ruta"), flutter::EncodableValue(ruta)},
  };
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  RegistrarCanalSistemaAnfitrion();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegistrarCanalSistemaAnfitrion() {
  host_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "ide_esp32/sistema_anfitrion",
          &flutter::StandardMethodCodec::GetInstance());

  host_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& metodo = call.method_name();
        const auto* args = call.arguments();

        if (metodo == "abrirArchivo") {
          ComGuard<IFileOpenDialog> dialog;
          HRESULT hr = ::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                          CLSCTX_INPROC_SERVER,
                                          IID_PPV_ARGS(&dialog.ptr));
          if (FAILED(hr) || dialog.ptr == nullptr) {
            result->Error("WIN32_DIALOG_ERROR",
                          "No se pudo inicializar IFileOpenDialog.");
            return;
          }

          DWORD opts = 0;
          dialog.ptr->GetOptions(&opts);
          dialog.ptr->SetOptions(opts | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST |
                                 FOS_PATHMUSTEXIST);

          const COMDLG_FILTERSPEC filtros[] = {
              {L"Código ESP32 (*.c;*.cpp;*.h;*.ino)",
               L"*.c;*.cpp;*.h;*.ino"},
              {L"C/C++ y Proyecto (*.c;*.cpp;*.h;*.hpp;*.cmake;*.json;*.txt)",
               L"*.c;*.cpp;*.h;*.hpp;*.cmake;*.json;*.txt"},
              {L"Todos los archivos (*.*)", L"*.*"},
          };
          dialog.ptr->SetFileTypes(
              static_cast<UINT>(sizeof(filtros) / sizeof(filtros[0])), filtros);

          const std::wstring titulo =
              Utf8ToWide(LeerArgumentoTexto(args, "titulo"));
          if (!titulo.empty()) {
            dialog.ptr->SetTitle(titulo.c_str());
          }
          EstablecerCarpetaInicial(
              dialog.ptr, LeerArgumentoTexto(args, "directorioInicial"));

          hr = dialog.ptr->Show(GetHandle());
          if (!SUCCEEDED(hr)) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          ComGuard<IShellItem> item;
          hr = dialog.ptr->GetResult(&item.ptr);
          if (FAILED(hr) || item.ptr == nullptr) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          PWSTR pszPath = nullptr;
          hr = item.ptr->GetDisplayName(SIGDN_FILESYSPATH, &pszPath);
          if (FAILED(hr) || pszPath == nullptr) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          const std::wstring wide_path(pszPath);
          ::CoTaskMemFree(pszPath);
          result->Success(flutter::EncodableValue(
              RespuestaRutaSeleccionada(WideToUtf8(wide_path))));
          return;
        }

        if (metodo == "guardarArchivoComo") {
          ComGuard<IFileSaveDialog> dialog;
          HRESULT hr = ::CoCreateInstance(CLSID_FileSaveDialog, nullptr,
                                          CLSCTX_INPROC_SERVER,
                                          IID_PPV_ARGS(&dialog.ptr));
          if (FAILED(hr) || dialog.ptr == nullptr) {
            result->Error("WIN32_DIALOG_ERROR",
                          "No se pudo inicializar IFileSaveDialog.");
            return;
          }

          DWORD opts = 0;
          dialog.ptr->GetOptions(&opts);
          dialog.ptr->SetOptions(opts | FOS_FORCEFILESYSTEM |
                                 FOS_OVERWRITEPROMPT | FOS_PATHMUSTEXIST);

          const COMDLG_FILTERSPEC filtros[] = {
              {L"Fuente C ESP-IDF (*.c)", L"*.c"},
              {L"Fuente C++ (*.cpp)", L"*.cpp"},
              {L"Cabecera C/C++ (*.h)", L"*.h"},
              {L"Sketch Arduino (*.ino)", L"*.ino"},
              {L"Todos los archivos (*.*)", L"*.*"},
          };
          dialog.ptr->SetFileTypes(
              static_cast<UINT>(sizeof(filtros) / sizeof(filtros[0])), filtros);

          const std::string nombre_utf8 =
              LeerArgumentoTexto(args, "nombreSugerido");
          UINT filter_index = 1;
          const wchar_t* ext_default = L"c";
          if (TerminaConInsensitivo(nombre_utf8, ".cpp")) {
            filter_index = 2;
            ext_default = L"cpp";
          } else if (TerminaConInsensitivo(nombre_utf8, ".h")) {
            filter_index = 3;
            ext_default = L"h";
          } else if (TerminaConInsensitivo(nombre_utf8, ".ino")) {
            filter_index = 4;
            ext_default = L"ino";
          }
          dialog.ptr->SetFileTypeIndex(filter_index);
          dialog.ptr->SetDefaultExtension(ext_default);

          const std::wstring nombre_wide = Utf8ToWide(nombre_utf8);
          if (!nombre_wide.empty()) {
            dialog.ptr->SetFileName(nombre_wide.c_str());
          }
          const std::wstring titulo =
              Utf8ToWide(LeerArgumentoTexto(args, "titulo"));
          if (!titulo.empty()) {
            dialog.ptr->SetTitle(titulo.c_str());
          }
          EstablecerCarpetaInicial(
              dialog.ptr, LeerArgumentoTexto(args, "directorioInicial"));

          hr = dialog.ptr->Show(GetHandle());
          if (!SUCCEEDED(hr)) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          ComGuard<IShellItem> item;
          hr = dialog.ptr->GetResult(&item.ptr);
          if (FAILED(hr) || item.ptr == nullptr) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          PWSTR pszPath = nullptr;
          hr = item.ptr->GetDisplayName(SIGDN_FILESYSPATH, &pszPath);
          if (FAILED(hr) || pszPath == nullptr) {
            result->Success(flutter::EncodableValue(RespuestaCancelada()));
            return;
          }

          const std::wstring wide_path(pszPath);
          ::CoTaskMemFree(pszPath);
          result->Success(flutter::EncodableValue(
              RespuestaRutaSeleccionada(WideToUtf8(wide_path))));
          return;
        }

        if (metodo == "cerrarAplicacion") {
          result->Success(flutter::EncodableValue(true));
          if (GetHandle() != nullptr) {
            ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
          }
          return;
        }

        result->NotImplemented();
      });
}

void FlutterWindow::OnDestroy() {
  if (host_channel_) {
    host_channel_->SetMethodCallHandler(nullptr);
    host_channel_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
