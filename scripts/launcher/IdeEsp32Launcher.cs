using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Threading;
using System.Windows.Forms;

namespace IdeEsp32Launcher
{
    internal static class Program
    {
        private const string HealthUrl = "http://127.0.0.1:8765/api/v1/salud";

        [STAThread]
        private static int Main()
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            string backendRoot = ResolveBackendRoot(baseDir);
            string coreBackendDir = backendRoot != null ? Path.Combine(backendRoot, "core", "backend") : null;
            string appExe = ResolveAppExecutable(baseDir);

            if (string.IsNullOrEmpty(appExe) || !File.Exists(appExe))
            {
                MessageBox.Show(
                    "No se encontro el ejecutable de la interfaz (app\\ide_app.exe).\n" +
                    "Ejecuta scripts\\empaquetar_release.ps1 o revisa la carpeta de instalacion.",
                    "IDE ESP32",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error
                );
                return 1;
            }

            Process backendProc = null;
            try
            {
                if (!BackendResponde())
                {
                    if (coreBackendDir == null || !Directory.Exists(coreBackendDir))
                    {
                        MessageBox.Show(
                            "No se encontro core\\backend para iniciar el servidor local del IDE.",
                            "IDE ESP32",
                            MessageBoxButtons.OK,
                            MessageBoxIcon.Error
                        );
                        return 1;
                    }

                    string pythonExe = ResolvePythonExecutable(baseDir, backendRoot);
                    if (string.IsNullOrEmpty(pythonExe))
                    {
                        MessageBox.Show(
                            "No se encontro Python para iniciar el backend (backend\\venv o Python en PATH).\n" +
                            "Ejecuta Instalar-Dependencias-Backend.bat primero.",
                            "IDE ESP32",
                            MessageBoxButtons.OK,
                            MessageBoxIcon.Error
                        );
                        return 1;
                    }

                    var psi = new ProcessStartInfo
                    {
                        FileName = pythonExe,
                        Arguments = "-m ide_core.main",
                        WorkingDirectory = coreBackendDir,
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        WindowStyle = ProcessWindowStyle.Hidden
                    };
                    psi.EnvironmentVariables["IDE_RELOAD"] = "0";
                    psi.EnvironmentVariables["PYTHONUTF8"] = "1";
                    psi.EnvironmentVariables["PYTHONIOENCODING"] = "utf-8";

                    string pythonPath = BuildPythonPath(backendRoot);
                    if (!string.IsNullOrEmpty(pythonPath))
                    {
                        string existing = psi.EnvironmentVariables["PYTHONPATH"];
                        psi.EnvironmentVariables["PYTHONPATH"] = string.IsNullOrEmpty(existing)
                            ? pythonPath
                            : pythonPath + ";" + existing;
                    }

                    backendProc = Process.Start(psi);
                    WaitForBackend(8000);
                }

                var uiPsi = new ProcessStartInfo
                {
                    FileName = appExe,
                    WorkingDirectory = Path.GetDirectoryName(appExe) ?? baseDir,
                    UseShellExecute = true
                };
                using (Process uiProc = Process.Start(uiPsi))
                {
                    if (uiProc != null)
                    {
                        uiProc.WaitForExit();
                        return uiProc.ExitCode;
                    }
                }
                return 0;
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "Error iniciando IDE ESP32: " + ex.Message,
                    "IDE ESP32",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error
                );
                return 1;
            }
            finally
            {
                StopProcessTree(backendProc);
            }
        }

        private static string ResolveBackendRoot(string baseDir)
        {
            string bundled = Path.Combine(baseDir, "backend");
            if (Directory.Exists(Path.Combine(bundled, "core", "backend")))
            {
                return bundled;
            }
            string repoFromDist = Path.GetFullPath(Path.Combine(baseDir, "..", ".."));
            if (Directory.Exists(Path.Combine(repoFromDist, "core", "backend")))
            {
                return repoFromDist;
            }
            if (Directory.Exists(Path.Combine(baseDir, "core", "backend")))
            {
                return baseDir;
            }
            return null;
        }

        private static string ResolveAppExecutable(string baseDir)
        {
            string[] candidates = new[]
            {
                Path.Combine(baseDir, "app", "ide_app.exe"),
                Path.Combine(baseDir, "ide_app.exe"),
                Path.GetFullPath(Path.Combine(baseDir, "..", "..", "apps", "ide", "build", "windows", "x64", "runner", "Release", "ide_app.exe"))
            };
            foreach (string cand in candidates)
            {
                if (File.Exists(cand))
                {
                    return cand;
                }
            }
            return null;
        }

        private static string ResolvePythonExecutable(string baseDir, string backendRoot)
        {
            var candidates = new List<string>
            {
                Path.Combine(backendRoot, "venv", "Scripts", "pythonw.exe"),
                Path.Combine(backendRoot, "venv", "Scripts", "python.exe"),
                Path.Combine(baseDir, "venv", "Scripts", "pythonw.exe"),
                Path.Combine(baseDir, "venv", "Scripts", "python.exe"),
                Path.GetFullPath(Path.Combine(baseDir, "..", "..", "venv", "Scripts", "pythonw.exe")),
                Path.GetFullPath(Path.Combine(baseDir, "..", "..", "venv", "Scripts", "python.exe"))
            };
            foreach (string cand in candidates)
            {
                if (File.Exists(cand))
                {
                    return cand;
                }
            }

            string pathEnv = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
            foreach (string dir in pathEnv.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(dir)) continue;
                string pw = Path.Combine(dir.Trim(), "pythonw.exe");
                if (File.Exists(pw)) return pw;
                string py = Path.Combine(dir.Trim(), "python.exe");
                if (File.Exists(py)) return py;
            }
            return null;
        }

        private static string BuildPythonPath(string backendRoot)
        {
            var paths = new List<string>();
            string coreDir = Path.Combine(backendRoot, "core", "backend");
            if (Directory.Exists(coreDir)) paths.Add(coreDir);

            string modulesDir = Path.Combine(backendRoot, "modules");
            if (Directory.Exists(modulesDir))
            {
                foreach (string mod in Directory.GetDirectories(modulesDir))
                {
                    string modBackend = Path.Combine(mod, "backend");
                    if (Directory.Exists(modBackend))
                    {
                        paths.Add(modBackend);
                    }
                }
            }
            return string.Join(";", paths);
        }

        private static bool BackendResponde()
        {
            try
            {
                var req = (HttpWebRequest)WebRequest.Create(HealthUrl);
                req.Timeout = 700;
                req.Method = "GET";
                using (var resp = (HttpWebResponse)req.GetResponse())
                {
                    return (int)resp.StatusCode == 200;
                }
            }
            catch
            {
                return false;
            }
        }

        private static void WaitForBackend(int timeoutMs)
        {
            var sw = Stopwatch.StartNew();
            while (sw.ElapsedMilliseconds < timeoutMs)
            {
                if (BackendResponde()) return;
                Thread.Sleep(250);
            }
        }

        private static void StopProcessTree(Process proc)
        {
            if (proc == null) return;
            try
            {
                if (!proc.HasExited)
                {
                    var killer = new ProcessStartInfo
                    {
                        FileName = "taskkill.exe",
                        Arguments = string.Format("/F /T /PID {0}", proc.Id),
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        WindowStyle = ProcessWindowStyle.Hidden
                    };
                    using (Process k = Process.Start(killer))
                    {
                        if (k != null) k.WaitForExit(3000);
                    }
                }
            }
            catch
            {
                // Ignorar si ya termino.
            }
            finally
            {
                proc.Dispose();
            }
        }
    }
}
