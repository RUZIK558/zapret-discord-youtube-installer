using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Principal;
using System.Text;
using System.Threading;

namespace ZapretSetup
{
    internal static class Program
    {
        private const string WorkDirName = "ZapretSetup";

        private static int Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;
            Console.Title = "Zapret: Discord + YouTube";

            foreach (string a in args)
            {
                if (a == "/help" || a == "-h" || a == "/?")
                {
                    PrintUsage();
                    return 0;
                }
            }

            if (!IsAdmin())
            {
                try
                {
                    var psi = new ProcessStartInfo(Assembly.GetExecutingAssembly().Location);
                    psi.Verb = "runas";
                    psi.UseShellExecute = true;
                    psi.Arguments = string.Join(" ", args);
                    Process.Start(psi);
                    Console.WriteLine("Запрошены права администратора (UAC)...");
                    return 0;
                }
                catch (Exception ex)
                {
                    Console.WriteLine("Не удалось повысить права: " + ex.Message);
                    return 2;
                }
            }

            try
            {
                string workDir = ExtractResources();

                foreach (string a in args)
                {
                    if (a == "/uninstall" || a == "-uninstall")
                        return Uninstall();
                }

                Console.WriteLine("=== Установка Zapret для Discord и YouTube ===");
                string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell", "v1.0", "powershell.exe");
                if (!File.Exists(ps)) ps = "powershell.exe";
                string script = Path.Combine(workDir, "install.ps1");
                return RunProcess(ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"", workDir);
            }
            catch (Exception ex)
            {
                Console.WriteLine("ОШИБКА: " + ex.Message);
                return 1;
            }
        }

        private static void PrintUsage()
        {
            Console.WriteLine("Zapret installer (Discord + YouTube only)");
            Console.WriteLine();
            Console.WriteLine("  setup.exe             установить / переустановить");
            Console.WriteLine("  setup.exe /uninstall  удалить zapret и C:\\zapret");
            Console.WriteLine("  setup.exe /help       эта справка");
            Console.WriteLine();
            Console.WriteLine("Требуется подтверждение UAC. Исходник: https://github.com/Flowseal/zapret-discord-youtube");
        }

        private static bool IsAdmin()
        {
            var id = WindowsIdentity.GetCurrent();
            var principal = new WindowsPrincipal(id);
            return principal.IsInRole(WindowsBuiltInRole.Administrator);
        }

        private static string ExtractResources()
        {
            string dir = Path.Combine(Path.GetTempPath(), WorkDirName);
            Directory.CreateDirectory(dir);
            Assembly asm = Assembly.GetExecutingAssembly();
            string[] names = asm.GetManifestResourceNames();
            foreach (string name in names)
            {
                using (Stream s = asm.GetManifestResourceStream(name))
                {
                    if (s == null) continue;
                    string fileName = name;
                    int comma = fileName.IndexOf(',');
                    if (comma >= 0) fileName = fileName.Substring(0, comma);
                    string target = Path.Combine(dir, Path.GetFileName(fileName));
                    using (var fs = new FileStream(target, FileMode.Create, FileAccess.Write, FileShare.Read))
                    {
                        s.CopyTo(fs);
                    }
                }
            }
            return dir;
        }

        private static int Uninstall()
        {
            Console.WriteLine("=== Удаление Zapret ===");
            RunCmd("sc.exe stop zapret");
            RunCmd("sc.exe delete zapret");
            RunCmd("taskkill /f /im winws2.exe");
            RunCmd("sc.exe stop WinDivert");
            RunCmd("sc.exe delete WinDivert");
            Thread.Sleep(3000);
            try
            {
                string dir = @"C:\zapret";
                if (Directory.Exists(dir))
                {
                    Directory.Delete(dir, true);
                    Console.WriteLine("Папка C:\\zapret удалена.");
                }
                else Console.WriteLine("Папка C:\\zapret уже отсутствует.");
            }
            catch (Exception ex)
            {
                Console.WriteLine("ВНИМАНИЕ: не удалось удалить C:\\zapret: " + ex.Message);
                return 1;
            }
            Console.WriteLine("ГОТОВО: Zapret удалён.");
            return 0;
        }

        private static void RunCmd(string command)
        {
            try
            {
                RunProcess("cmd.exe", "/c " + command, Environment.GetFolderPath(Environment.SpecialFolder.System));
            }
            catch { }
        }

        private static int RunProcess(string file, string arguments, string workingDir)
        {
            var psi = new ProcessStartInfo(file);
            psi.Arguments = arguments;
            psi.WorkingDirectory = workingDir;
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;

            using (var p = Process.Start(psi))
            {
                p.OutputDataReceived += (sender, e) => { if (e.Data != null) Console.WriteLine(e.Data); };
                p.ErrorDataReceived += (sender, e) => { if (e.Data != null) Console.Error.WriteLine(e.Data); };
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                p.WaitForExit();
                return p.ExitCode;
            }
        }
    }
}
