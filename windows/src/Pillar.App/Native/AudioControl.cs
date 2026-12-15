using System.Runtime.InteropServices;

namespace Pillar.App.Native;

/// <summary>
/// Mute state of the default speakers and microphone through the public Core Audio endpoint API.
/// Every call is guarded: machines without an audio device or without a capture device simply report null.
/// </summary>
internal static class AudioControl
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] private class MMDeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object endpoint);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetMasterVolumeLevel(float level, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float level);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
        [PreserveSig] int SetChannelVolumeLevel(uint channel, float level, ref Guid context);
        [PreserveSig] int SetChannelVolumeLevelScalar(uint channel, float level, ref Guid context);
        [PreserveSig] int GetChannelVolumeLevel(uint channel, out float level);
        [PreserveSig] int GetChannelVolumeLevelScalar(uint channel, out float level);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context);
        [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }

    private const int ERender = 0, ECapture = 1, EMultimedia = 1;

    private static IAudioEndpointVolume? Endpoint(int flow)
    {
        try
        {
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
            if (enumerator.GetDefaultAudioEndpoint(flow, EMultimedia, out var device) != 0) return null;
            var iid = typeof(IAudioEndpointVolume).GUID;
            return device.Activate(ref iid, 23, IntPtr.Zero, out var obj) == 0 ? obj as IAudioEndpointVolume : null;
        }
        catch (Exception e) when (e is COMException or InvalidCastException or DllNotFoundException) { return null; }
    }

    public static bool? IsMuted(bool microphone)
    {
        try { return Endpoint(microphone ? ECapture : ERender) is { } ep && ep.GetMute(out var m) == 0 ? m : null; }
        catch (COMException) { return null; }
    }

    /// <summary>Flips the mute state. Returns the new state, or null when there is no such device.</summary>
    public static bool? ToggleMute(bool microphone)
    {
        try
        {
            if (Endpoint(microphone ? ECapture : ERender) is not { } ep || ep.GetMute(out var current) != 0) return null;
            var context = Guid.Empty;
            return ep.SetMute(!current, ref context) == 0 ? !current : null;
        }
        catch (COMException) { return null; }
    }
}
