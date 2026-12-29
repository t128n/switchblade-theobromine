# Switchblade runs each Windows command in a job object that kills what the command leaves behind.
# This does the same, and checks that Keep Awake survives while an ordinary child does not.
param([Parameter(Mandatory)][string]$Program, [switch]$Inside)
$ErrorActionPreference = 'Stop'

if ($Inside) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Job {
    [StructLayout(LayoutKind.Sequential)] struct Limits {
        public long a, b; public uint Flags; public UIntPtr c, d; public uint e; public UIntPtr f; public uint g, h;
        public ulong i, j, k, l, m, n; public UIntPtr o, p, q, r;
    }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateJobObjectW(IntPtr sec, IntPtr name);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr job, int kind, ref Limits l, int size);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    public static void Enter() {
        var l = new Limits { Flags = 0x2000 }; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        IntPtr job = CreateJobObjectW(IntPtr.Zero, IntPtr.Zero);
        if (job == IntPtr.Zero || !SetInformationJobObject(job, 9, ref l, Marshal.SizeOf(l)) || !AssignProcessToJobObject(job, GetCurrentProcess()))
            throw new System.ComponentModel.Win32Exception();
    }
}
'@
    [Job]::Enter()
    $child = Start-Process ping -ArgumentList '-n', '120', '127.0.0.1' -WindowStyle Hidden -PassThru
    "control=$($child.Id)"
    & $Program on 5m
    exit $LASTEXITCODE
}

$out = pwsh -NoProfile -File $PSCommandPath -Program $Program -Inside
$code = $LASTEXITCODE
$out
if ($code -ne 0) { throw "the command failed inside the job ($code)" }
Start-Sleep 2
$control = [int](($out | Select-String '^control=(\d+)').Matches[0].Groups[1].Value)
if (Get-Process -Id $control -ErrorAction SilentlyContinue) { throw 'the control child survived, so this test proves nothing' }
$status = & $Program status
$status
if ($status -notlike 'Keep Awake is on*') { throw 'Keep Awake died with the job' }
& $Program off
