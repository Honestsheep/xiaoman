using System;
using System.IO;
using System.Windows;
using System.Windows.Threading;

namespace XiaoMan;

public partial class App : Application
{
    public static PetController Controller { get; private set; } = null!;

    static void Log(string s)
    {
        try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "xm_log.txt"), DateTime.Now.ToString("HH:mm:ss ") + s + "\n"); } catch { }
    }

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        DispatcherUnhandledException += (_, a) =>
        {
            Log("UNHANDLED " + a.Exception);
            a.Handled = true;
        };
        Log("start");
        try
        {
            Controller = new PetController();
            Controller.Boot();
            Log("boot ok");
        }
        catch (Exception ex) { Log("BOOT FAIL " + ex); }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        try { Controller?.WillTerminate(); } catch { }
        base.OnExit(e);
    }
}
