// Read-only native helpers for tools/win-provenance.ps1.
// No process termination, service configuration, registry writes, or file mutation lives here.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Xml;
using Microsoft.Win32;

namespace OpsWinProvenance
{
    public sealed class ProcessRow
    {
        public int Pid;
        public int ParentPid;
        public string Name;
        public string Path;
        public int Threads;
        public double CpuSec;
    }

    public sealed class CertRow
    {
        public bool Exists;
        public bool HasCert;
        public string Subject = "";
        public string Thumbprint = "";
    }

    public sealed class NetRow
    {
        public string Protocol;
        public string LocalAddress;
        public int LocalPort;
        public string RemoteAddress;
        public int RemotePort;
        public int State;
        public int Pid;
    }

    public sealed class ServiceRegRow
    {
        public string Name;
        public string DisplayName;
        public string Description;
        public string ImagePath;
        public string ServiceDll;
        public string Account;
        public string[] Dependencies;
        public int StartType;
        public bool DelayedAutoStart;
        public int RawType;
    }

    public sealed class ServiceStatusRow
    {
        public string Name;
        public int State;
        public int Pid;
        public int RawType;
        public int ExitCode;
    }

    public sealed class MetaRow
    {
        public bool Exists;
        public string Product = "";
        public string Description = "";
        public string Company = "";
        public string ProductVersion = "";
        public string FileVersion = "";
        public string OriginalFilename = "";
        public long SizeBytes;
        public string LastWriteUtc = "";
        public string Dir = "";
        public string DirCreatedUtc = "";
    }

    public static class Native
    {
        private const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        private static readonly IntPtr InvalidHandle = new IntPtr(-1);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct PROCESSENTRY32W
        {
            public uint dwSize;
            public uint cntUsage;
            public uint th32ProcessID;
            public IntPtr th32DefaultHeapID;
            public uint th32ModuleID;
            public uint cntThreads;
            public uint th32ParentProcessID;
            public int pcPriClassBase;
            public uint dwFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
            public string szExeFile;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr CreateToolhelp32Snapshot(uint dwFlags, uint th32ProcessID);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool Process32FirstW(IntPtr hSnapshot, ref PROCESSENTRY32W lppe);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool Process32NextW(IntPtr hSnapshot, ref PROCESSENTRY32W lppe);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool CloseHandle(IntPtr hObject);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool QueryFullProcessImageNameW(IntPtr hProcess, uint dwFlags, StringBuilder lpExeName, ref uint lpdwSize);

        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetWindowTextLengthW(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [StructLayout(LayoutKind.Sequential)]
        private struct FILETIME
        {
            public uint LowDateTime;
            public uint HighDateTime;
            public ulong Value { get { return ((ulong)HighDateTime << 32) | LowDateTime; } }
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetProcessTimes(IntPtr hProcess, out FILETIME creation, out FILETIME exit, out FILETIME kernel, out FILETIME user);

        private static double TryCpuSeconds(int pid)
        {
            IntPtr h = IntPtr.Zero;
            try
            {
                h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
                if (h == IntPtr.Zero) return 0;
                FILETIME creation, exit, kernel, user;
                if (!GetProcessTimes(h, out creation, out exit, out kernel, out user)) return 0;
                return (kernel.Value + user.Value) / 10000000.0;
            }
            catch { return 0; }
            finally { if (h != IntPtr.Zero) CloseHandle(h); }
        }

        private static string TryProcessImagePath(int pid)
        {
            IntPtr h = IntPtr.Zero;
            try
            {
                h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
                if (h == IntPtr.Zero) return "";
                uint size = 32768;
                StringBuilder sb = new StringBuilder((int)size);
                if (!QueryFullProcessImageNameW(h, 0, sb, ref size)) return "";
                return sb.ToString(0, (int)size);
            }
            catch
            {
                return "";
            }
            finally
            {
                if (h != IntPtr.Zero) CloseHandle(h);
            }
        }

        public static ProcessRow[] SnapshotProcesses()
        {
            var rows = new List<ProcessRow>();
            IntPtr snap = CreateToolhelp32Snapshot(0x00000002, 0);
            if (snap == InvalidHandle)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateToolhelp32Snapshot failed");
            try
            {
                var pe = new PROCESSENTRY32W();
                pe.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32W));
                if (!Process32FirstW(snap, ref pe))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Process32FirstW failed");
                do
                {
                    var row = new ProcessRow();
                    row.Pid = unchecked((int)pe.th32ProcessID);
                    row.ParentPid = unchecked((int)pe.th32ParentProcessID);
                    row.Name = pe.szExeFile ?? "";
                    row.Threads = unchecked((int)pe.cntThreads);
                    row.Path = TryProcessImagePath(row.Pid);
                    row.CpuSec = TryCpuSeconds(row.Pid);
                    rows.Add(row);
                } while (Process32NextW(snap, ref pe));
            }
            finally
            {
                CloseHandle(snap);
            }
            return rows.ToArray();
        }

        public static int GetForegroundPid()
        {
            try
            {
                IntPtr h = GetForegroundWindow();
                if (h == IntPtr.Zero) return 0;
                uint pid;
                GetWindowThreadProcessId(h, out pid);
                return unchecked((int)pid);
            }
            catch { return 0; }
        }

        public static int[] GetVisibleWindowPids()
        {
            var pids = new HashSet<int>();
            try
            {
                EnumWindows(delegate(IntPtr h, IntPtr l)
                {
                    try
                    {
                        if (IsWindowVisible(h) && GetWindowTextLengthW(h) > 0)
                        {
                            uint pid;
                            GetWindowThreadProcessId(h, out pid);
                            if (pid != 0) pids.Add(unchecked((int)pid));
                        }
                    }
                    catch { }
                    return true;
                }, IntPtr.Zero);
            }
            catch { }
            var arr = new int[pids.Count];
            pids.CopyTo(arr);
            Array.Sort(arr);
            return arr;
        }

        [DllImport("iphlpapi.dll", SetLastError = true)]
        private static extern uint GetExtendedTcpTable(IntPtr pTcpTable, ref int pdwSize, bool bOrder, int ulAf, int tableClass, uint reserved);

        private static int HostPort(uint raw)
        {
            uint low = raw & 0xFFFF;
            return (int)(((low & 0xFF) << 8) | ((low >> 8) & 0xFF));
        }

        private static string FormatIPv4(uint value)
        {
            return string.Format("{0}.{1}.{2}.{3}",
                value & 0xFF, (value >> 8) & 0xFF, (value >> 16) & 0xFF, (value >> 24) & 0xFF);
        }

        private static string FormatIPv6(IntPtr ptr)
        {
            byte[] bytes = new byte[16];
            Marshal.Copy(ptr, bytes, 0, 16);
            try
            {
                IPAddress ip = new IPAddress(bytes);
                if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
                return ip.ToString();
            }
            catch
            {
                return "::";
            }
        }

        private static void ReadTable(int af, int tableClass, bool tcp, List<NetRow> rows)
        {
            int size = 0;
            uint first = GetExtendedTcpTable(IntPtr.Zero, ref size, false, af, tableClass, 0);
            if (first != 122 && first != 0) return;
            if (size <= 0) return;
            IntPtr buf = IntPtr.Zero;
            try
            {
                buf = Marshal.AllocHGlobal(size);
                uint ret = GetExtendedTcpTable(buf, ref size, false, af, tableClass, 0);
                if (ret != 0) return;
                int count = Marshal.ReadInt32(buf, 0);
                int stride;
                if (af == 2) stride = tcp ? 24 : 12;
                else stride = tcp ? 56 : 28;
                for (int i = 0; i < count; i++)
                {
                    IntPtr p = IntPtr.Add(buf, 4 + i * stride);
                    var row = new NetRow();
                    row.Protocol = tcp ? "TCP" : "UDP";
                    if (af == 2 && tcp)
                    {
                        row.State = Marshal.ReadInt32(p, 0);
                        row.LocalAddress = FormatIPv4(unchecked((uint)Marshal.ReadInt32(p, 4)));
                        row.LocalPort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 8)));
                        row.RemoteAddress = FormatIPv4(unchecked((uint)Marshal.ReadInt32(p, 12)));
                        row.RemotePort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 16)));
                        row.Pid = Marshal.ReadInt32(p, 20);
                    }
                    else if (af == 2 && !tcp)
                    {
                        row.State = 0;
                        row.LocalAddress = FormatIPv4(unchecked((uint)Marshal.ReadInt32(p, 0)));
                        row.LocalPort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 4)));
                        row.RemoteAddress = "";
                        row.RemotePort = 0;
                        row.Pid = Marshal.ReadInt32(p, 8);
                    }
                    else if (af == 23 && tcp)
                    {
                        row.LocalAddress = FormatIPv6(p);
                        row.LocalPort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 20)));
                        row.RemoteAddress = FormatIPv6(IntPtr.Add(p, 24));
                        row.RemotePort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 44)));
                        row.State = Marshal.ReadInt32(p, 48);
                        row.Pid = Marshal.ReadInt32(p, 52);
                    }
                    else
                    {
                        row.State = 0;
                        row.LocalAddress = FormatIPv6(p);
                        row.LocalPort = HostPort(unchecked((uint)Marshal.ReadInt32(p, 20)));
                        row.RemoteAddress = "";
                        row.RemotePort = 0;
                        row.Pid = Marshal.ReadInt32(p, 24);
                    }
                    rows.Add(row);
                }
            }
            finally
            {
                if (buf != IntPtr.Zero) Marshal.FreeHGlobal(buf);
            }
        }

        public static NetRow[] GetNetworkRows()
        {
            var rows = new List<NetRow>();
            ReadTable(2, 5, true, rows);       // AF_INET, TCP_TABLE_OWNER_PID_ALL
            ReadTable(23, 5, true, rows);      // AF_INET6
            ReadTable(2, 1, false, rows);      // UDP_TABLE_OWNER_PID
            ReadTable(23, 1, false, rows);
            return rows.ToArray();
        }

        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
        private static extern int SHLoadIndirectString(string pszSource, StringBuilder pszOutBuf, uint cchOutBuf, IntPtr ppvReserved);

        public static string ResolveIndirect(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) return "";
            string s = value.Trim();
            if (!s.StartsWith("@")) return s;
            try
            {
                string candidate = Environment.ExpandEnvironmentVariables(s);
                var sb = new StringBuilder(2048);
                if (SHLoadIndirectString(candidate, sb, (uint)sb.Capacity, IntPtr.Zero) == 0 && sb.Length > 0)
                    return sb.ToString();
                sb.Length = 0;
                if (candidate != s && SHLoadIndirectString(s, sb, (uint)sb.Capacity, IntPtr.Zero) == 0 && sb.Length > 0)
                    return sb.ToString();
            }
            catch { }
            return s;
        }

        private static string[] ReadMulti(RegistryKey key, string name)
        {
            object value = key.GetValue(name);
            if (value == null) return new string[0];
            string[] arr = value as string[];
            if (arr != null) return arr;
            return new[] { value.ToString() };
        }

        public static ServiceRegRow[] GetServiceRegistrations()
        {
            var rows = new List<ServiceRegRow>();
            using (RegistryKey root = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services"))
            {
                if (root == null) return rows.ToArray();
                foreach (string name in root.GetSubKeyNames())
                {
                    try
                    {
                        using (RegistryKey k = root.OpenSubKey(name))
                        {
                            if (k == null) continue;
                            var row = new ServiceRegRow();
                            row.Name = name;
                            // Indirect display strings are resolved by SCM (ServiceController) or on demand
                            // for third-party/suspect descriptions. Resolving all 800+ resources here costs >1.5s.
                            row.DisplayName = Convert.ToString(k.GetValue("DisplayName") ?? "");
                            if (string.IsNullOrWhiteSpace(row.DisplayName)) row.DisplayName = name;
                            row.Description = Convert.ToString(k.GetValue("Description") ?? "");
                            row.ImagePath = Environment.ExpandEnvironmentVariables(Convert.ToString(k.GetValue("ImagePath") ?? ""));
                            row.Account = Convert.ToString(k.GetValue("ObjectName") ?? "");
                            try { row.StartType = Convert.ToInt32(k.GetValue("Start") ?? 3); } catch { row.StartType = 3; }
                            try { row.DelayedAutoStart = Convert.ToInt32(k.GetValue("DelayedAutoStart") ?? 0) != 0; } catch { row.DelayedAutoStart = false; }
                            try { row.RawType = Convert.ToInt32(k.GetValue("Type") ?? 0); } catch { row.RawType = 0; }
                            row.Dependencies = ReadMulti(k, "DependOnService");
                            using (RegistryKey p = k.OpenSubKey("Parameters"))
                            {
                                if (p != null)
                                {
                                    object dll = p.GetValue("ServiceDll");
                                    if (dll != null) row.ServiceDll = Environment.ExpandEnvironmentVariables(Convert.ToString(dll));
                                }
                            }
                            if (string.IsNullOrEmpty(row.ServiceDll))
                            {
                                object dll = k.GetValue("ServiceDll");
                                if (dll != null) row.ServiceDll = Environment.ExpandEnvironmentVariables(Convert.ToString(dll));
                            }
                            rows.Add(row);
                        }
                    }
                    catch { }
                }
            }
            return rows.ToArray();
        }

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
        private static extern IntPtr OpenSCManagerW(string lpMachineName, string lpDatabaseName, uint dwDesiredAccess);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
        private static extern IntPtr OpenServiceW(IntPtr hSCManager, string lpServiceName, uint dwDesiredAccess);

        [DllImport("advapi32.dll", SetLastError = true, ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool QueryServiceStatusEx(IntPtr hService, int infoLevel, IntPtr lpBuffer, uint cbBufSize, out uint pcbBytesNeeded);

        [DllImport("advapi32.dll", SetLastError = true, ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseServiceHandle(IntPtr hSCObject);

        /// <summary>Read runtime state and owning PID for each named service (Works for drivers too).</summary>
        public static ServiceStatusRow[] GetServiceStatuses(string[] names)
        {
            var rows = new List<ServiceStatusRow>();
            if (names == null) return rows.ToArray();
            IntPtr scm = OpenSCManagerW(null, null, 0x0001);
            if (scm == IntPtr.Zero)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "OpenSCManager failed");
            IntPtr buf = IntPtr.Zero;
            try
            {
                const uint QUERY_STATUS = 0x0004;
                // SERVICE_STATUS_PROCESS is 36 bytes.
                buf = Marshal.AllocHGlobal(36);
                foreach (string name in names)
                {
                    if (string.IsNullOrEmpty(name)) continue;
                    IntPtr h = OpenServiceW(scm, name, QUERY_STATUS);
                    if (h == IntPtr.Zero) continue;
                    try
                    {
                        uint needed;
                        if (QueryServiceStatusEx(h, 0, buf, 36, out needed))
                        {
                            rows.Add(new ServiceStatusRow
                            {
                                Name = name,
                                RawType = Marshal.ReadInt32(buf, 0),
                                State = Marshal.ReadInt32(buf, 4),
                                ExitCode = Marshal.ReadInt32(buf, 12),
                                Pid = Marshal.ReadInt32(buf, 28)
                            });
                        }
                    }
                    finally { CloseServiceHandle(h); }
                }
            }
            finally
            {
                if (buf != IntPtr.Zero) Marshal.FreeHGlobal(buf);
                CloseServiceHandle(scm);
            }
            return rows.ToArray();
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct WINTRUST_FILE_INFO
        {
            public uint cbStruct;
            public IntPtr pcwszFilePath;
            public IntPtr hFile;
            public IntPtr pgKnownSubject;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct WINTRUST_DATA
        {
            public uint cbStruct;
            public IntPtr pPolicyCallbackData;
            public IntPtr pSIPClientData;
            public uint dwUIChoice;
            public uint fdwRevocationChecks;
            public uint dwUnionChoice;
            public IntPtr pFile;
            public uint dwStateAction;
            public IntPtr hWVTStateData;
            public IntPtr pwszURLReference;
            public uint dwProvFlags;
            public uint dwUIContext;
            public IntPtr pSignatureSettings;
        }

        [DllImport("wintrust.dll", CharSet = CharSet.Unicode, PreserveSig = true, SetLastError = false)]
        private static extern int WinVerifyTrust(IntPtr hwnd, [MarshalAs(UnmanagedType.LPStruct)] Guid pgActionID, ref WINTRUST_DATA pWVTData);

        private static readonly Guid WINTRUST_ACTION_GENERIC_VERIFY_V2 = new Guid("00AAC56B-CD44-11d0-8CC2-00C04FC295EE");

        private static int VerifyOne(string path)
        {
            IntPtr pathPtr = IntPtr.Zero;
            IntPtr fileInfoPtr = IntPtr.Zero;
            try
            {
                var fileInfo = new WINTRUST_FILE_INFO();
                fileInfo.cbStruct = (uint)Marshal.SizeOf(typeof(WINTRUST_FILE_INFO));
                pathPtr = Marshal.StringToHGlobalUni(path);
                fileInfo.pcwszFilePath = pathPtr;
                fileInfo.hFile = IntPtr.Zero;
                fileInfo.pgKnownSubject = IntPtr.Zero;
                fileInfoPtr = Marshal.AllocHGlobal((int)fileInfo.cbStruct);
                Marshal.StructureToPtr(fileInfo, fileInfoPtr, false);

                var data = new WINTRUST_DATA();
                data.cbStruct = (uint)Marshal.SizeOf(typeof(WINTRUST_DATA));
                data.dwUIChoice = 2;             // WTD_UI_NONE
                data.fdwRevocationChecks = 0;    // WTD_REVOKE_NONE
                data.dwUnionChoice = 1;          // WTD_CHOICE_FILE
                data.pFile = fileInfoPtr;
                data.dwStateAction = 1;          // WTD_STATEACTION_VERIFY
                data.dwProvFlags = 0x00001000;   // WTD_CACHE_ONLY_URL_RETRIEVAL: no online chain/CRL stalls
                int result = WinVerifyTrust(IntPtr.Zero, WINTRUST_ACTION_GENERIC_VERIFY_V2, ref data);
                data.dwStateAction = 2;          // WTD_STATEACTION_CLOSE
                WinVerifyTrust(IntPtr.Zero, WINTRUST_ACTION_GENERIC_VERIFY_V2, ref data);
                return result;
            }
            catch
            {
                return unchecked((int)0x80004005);
            }
            finally
            {
                if (fileInfoPtr != IntPtr.Zero) Marshal.FreeHGlobal(fileInfoPtr);
                if (pathPtr != IntPtr.Zero) Marshal.FreeHGlobal(pathPtr);
            }
        }

        private static string CleanMeta(string value)
        {
            if (string.IsNullOrEmpty(value)) return "";
            return Regex.Replace(value.Replace('\r', ' ').Replace('\n', ' ').Replace('\t', ' '), @"\s{2,}", " ").Trim();
        }

        /// <summary>Parallel batch read of PE version metadata and directory creation time (read-only).</summary>
        public static MetaRow[] ReadMetadata(string[] paths)
        {
            if (paths == null) return new MetaRow[0];
            var result = new MetaRow[paths.Length];
            Parallel.For(0, paths.Length, new ParallelOptions { MaxDegreeOfParallelism = Math.Min(Environment.ProcessorCount, 16) }, i =>
            {
                var row = new MetaRow();
                result[i] = row;
                string path = paths[i];
                if (string.IsNullOrWhiteSpace(path)) return;
                try
                {
                    var fi = new FileInfo(path);
                    if (!fi.Exists) return;
                    row.Exists = true;
                    row.SizeBytes = fi.Length;
                    row.LastWriteUtc = fi.LastWriteTimeUtc.ToString("o");
                    row.Dir = fi.DirectoryName ?? "";
                    try
                    {
                        var di = new DirectoryInfo(row.Dir);
                        if (di.Exists) row.DirCreatedUtc = di.CreationTimeUtc.ToString("o");
                    }
                    catch { }
                    try
                    {
                        var vi = FileVersionInfo.GetVersionInfo(path);
                        row.Product = CleanMeta(vi.ProductName);
                        row.Description = CleanMeta(vi.FileDescription);
                        row.Company = CleanMeta(vi.CompanyName);
                        row.ProductVersion = CleanMeta(vi.ProductVersion);
                        row.FileVersion = CleanMeta(vi.FileVersion);
                        row.OriginalFilename = CleanMeta(vi.OriginalFilename);
                    }
                    catch { }
                }
                catch { }
            });
            return result;
        }

        /// <summary>Parallel existence + embedded signer certificate pre-read (read-only).</summary>
        public static CertRow[] ReadCertificates(string[] paths)
        {
            if (paths == null) return new CertRow[0];
            var result = new CertRow[paths.Length];
            Parallel.For(0, paths.Length, new ParallelOptions { MaxDegreeOfParallelism = Math.Min(Environment.ProcessorCount, 16) }, i =>
            {
                var row = new CertRow();
                result[i] = row;
                string path = paths[i];
                if (string.IsNullOrWhiteSpace(path)) return;
                row.Exists = File.Exists(path);
                if (!row.Exists) return;
                try
                {
                    var cert = X509Certificate.CreateFromSignedFile(path);
                    row.HasCert = cert != null;
                    if (cert != null)
                    {
                        row.Subject = CleanMeta(cert.Subject);
                        row.Thumbprint = cert.GetCertHashString() ?? "";
                    }
                }
                catch { }
            });
            return result;
        }

        /// <summary>Parallel WinVerifyTrust for embedded signatures. Catalog signatures are resolved by the caller.</summary>
        public static Dictionary<string, int> VerifyFiles(string[] paths)
        {
            var result = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            if (paths == null || paths.Length == 0) return result;
            int[] code = new int[paths.Length];
            Parallel.For(0, paths.Length, new ParallelOptions { MaxDegreeOfParallelism = 64 }, i =>
            {
                code[i] = VerifyOne(paths[i]);
            });
            for (int i = 0; i < paths.Length; i++) result[paths[i]] = code[i];
            return result;
        }
    }

    /// <summary>One trigger parsed from a Task Scheduler XML definition.</summary>
    public sealed class TaskTriggerInfo
    {
        public string Kind = "";
        public bool Enabled = true;
        public string Delay = "";
        public string StartBoundary = "";
        public string EndBoundary = "";
        public string RepetitionInterval = "";
        public string RepetitionDuration = "";
        public string UserId = "";
        public string StateChange = "";
        public string LogPath = "";
        public string EventId = "";
        public string Subscription = "";
        public string Human = "";
    }

    /// <summary>One action parsed from a Task Scheduler XML definition.</summary>
    public sealed class TaskActionInfo
    {
        public string Kind = "";
        public string Path = "";
        public string Arguments = "";
        public string WorkingDirectory = "";
        public string ClassId = "";
        public string ComServer = "";
        public string Command = "";
        public string[] Targets = new string[0];
        public string HostKind = "";
        public bool HiddenHint = false;
    }

    /// <summary>Parsed Task Scheduler XML definition (read-only, no execution).</summary>
    public sealed class TaskXmlInfo
    {
        public string Author = "";
        public string Description = "";
        public string Uri = "";
        public string Version = "";
        public string PrincipalUserId = "";
        public string PrincipalGroupId = "";
        public string PrincipalLogonType = "";
        public string PrincipalRunLevel = "";
        public string IdleDuration = "";
        public string IdleWaitTimeout = "";
        public string ExecutionTimeLimit = "";
        public bool RunOnlyIfIdle = false;
        public bool Hidden = false;
        public bool AllowStartIfOnBatteries = true;
        public bool DontStopIfGoingOnBatteries = true;
        public TaskTriggerInfo[] Triggers = new TaskTriggerInfo[0];
        public TaskActionInfo[] Actions = new TaskActionInfo[0];
        public string ParseError = "";
    }

    /// <summary>
    /// Read-only Task Scheduler XML parser: trigger humanization, action unwrapping
    /// (cmd/powershell/mshta/rundll32), and COM handler registry resolution.
    /// No task is registered, started, stopped, disabled, or deleted here.
    /// </summary>
    public static class TaskXml
    {
        private static readonly Regex TokenRe = new Regex("\"([^\"]*)\"|'([^']*)'|(\\S+)", RegexOptions.Compiled);
        private static readonly Regex DurationRe = new Regex("^P(?:(\\d+)W)?(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:(\\d+)S)?)?$", RegexOptions.Compiled | RegexOptions.IgnoreCase);
        private static readonly Regex HiddenRe = new Regex("(?i)(?:-windowstyle\\b[^;]*?\\b(?:hidden|1)\\b)|(?:\\s-w\\s+h(?:idden)?\\b)|(?:(?:^|\\s)/b(?:\\s|$))|(?:-enc(?:odedcommand)?\\b)", RegexOptions.Compiled);
        private static readonly HashSet<string> WrapperHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "cmd.exe", "powershell.exe", "pwsh.exe", "rundll32.exe", "mshta.exe", "wscript.exe", "cscript.exe", "regsvr32.exe" };
        private static readonly HashSet<string> TargetExts = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { ".exe", ".dll", ".com", ".bat", ".cmd", ".ps1", ".psm1", ".vbs", ".vbe", ".js", ".jse", ".wsf", ".wsh", ".hta", ".msi", ".msc", ".cpl", ".scr", ".py", ".pyw", ".jar", ".lnk" };

        public static TaskXmlInfo[] ParseTaskXmls(string[] xmls)
        {
            if (xmls == null) return new TaskXmlInfo[0];
            var result = new TaskXmlInfo[xmls.Length];
            Parallel.For(0, xmls.Length, new ParallelOptions { MaxDegreeOfParallelism = Math.Min(Environment.ProcessorCount, 8) }, i =>
            {
                try { result[i] = ParseTaskXml(xmls[i]); }
                catch (Exception ex) { result[i] = new TaskXmlInfo(); result[i].ParseError = ex.Message; }
            });
            for (int i = 0; i < result.Length; i++) { if (result[i] == null) { result[i] = new TaskXmlInfo(); result[i].ParseError = "parser returned null"; } }
            return result;
        }

        public static TaskXmlInfo ParseTaskXml(string xml)
        {
            var info = new TaskXmlInfo();
            if (string.IsNullOrWhiteSpace(xml)) { info.ParseError = "empty task xml"; return info; }
            var doc = new XmlDocument();
            doc.XmlResolver = null;
            doc.LoadXml(xml);
            XmlElement root = doc.DocumentElement;
            if (root == null) { info.ParseError = "missing task root"; return info; }
            info.Version = root.GetAttribute("version");
            XmlElement regInfo = ChildEl(root, "RegistrationInfo");
            if (regInfo != null)
            {
                info.Author = ChildText(regInfo, "Author");
                info.Description = ChildText(regInfo, "Description");
                info.Uri = ChildText(regInfo, "URI");
            }
            XmlElement principals = ChildEl(root, "Principals");
            XmlElement principal = principals != null ? ChildEl(principals, "Principal") : null;
            if (principal != null)
            {
                info.PrincipalUserId = ChildText(principal, "UserId");
                info.PrincipalGroupId = ChildText(principal, "GroupId");
                info.PrincipalLogonType = ChildText(principal, "LogonType");
                info.PrincipalRunLevel = ChildText(principal, "RunLevel");
            }
            XmlElement settings = ChildEl(root, "Settings");
            if (settings != null)
            {
                info.Hidden = ChildBool(settings, "Hidden", false);
                info.AllowStartIfOnBatteries = ChildBool(settings, "AllowStartIfOnBatteries", true);
                info.DontStopIfGoingOnBatteries = ChildBool(settings, "DontStopIfGoingOnBatteries", true);
                info.ExecutionTimeLimit = ChildText(settings, "ExecutionTimeLimit");
                XmlElement idle = ChildEl(settings, "IdleSettings");
                if (idle != null)
                {
                    info.IdleDuration = ChildText(idle, "IdleDuration");
                    info.IdleWaitTimeout = ChildText(idle, "IdleWaitTimeout");
                    info.RunOnlyIfIdle = ChildBool(idle, "RunOnlyIfIdle", false);
                }
            }
            var triggers = new List<TaskTriggerInfo>();
            XmlElement triggersEl = ChildEl(root, "Triggers");
            if (triggersEl != null)
            {
                foreach (XmlNode n in triggersEl.ChildNodes)
                {
                    var el = n as XmlElement;
                    if (el == null) continue;
                    try { triggers.Add(ParseTrigger(el)); }
                    catch { }
                }
            }
            if (!string.IsNullOrEmpty(info.IdleDuration))
            {
                foreach (var tr in triggers)
                {
                    if (string.Equals(tr.Kind, "IdleTrigger", StringComparison.OrdinalIgnoreCase) && string.IsNullOrEmpty(tr.Delay))
                        tr.Human += "（空闲 " + IsoDurationToText(info.IdleDuration) + " 后）";
                }
            }
            info.Triggers = triggers.ToArray();
            var actions = new List<TaskActionInfo>();
            XmlElement actionsEl = ChildEl(root, "Actions");
            if (actionsEl != null)
            {
                foreach (XmlNode n in actionsEl.ChildNodes)
                {
                    var el = n as XmlElement;
                    if (el == null) continue;
                    try { actions.Add(ParseAction(el)); }
                    catch { }
                }
            }
            info.Actions = actions.ToArray();
            return info;
        }

        private static XmlElement ChildEl(XmlElement parent, string local)
        {
            if (parent == null) return null;
            foreach (XmlNode n in parent.ChildNodes)
            {
                var e = n as XmlElement;
                if (e != null && string.Equals(e.LocalName, local, StringComparison.OrdinalIgnoreCase)) return e;
            }
            return null;
        }

        private static string ChildText(XmlElement parent, string local)
        {
            XmlElement e = ChildEl(parent, local);
            return e == null ? "" : (e.InnerText ?? "").Trim();
        }

        private static bool ChildBool(XmlElement parent, string local, bool dflt)
        {
            string t = ChildText(parent, local);
            bool b;
            if (!string.IsNullOrEmpty(t) && bool.TryParse(t, out b)) return b;
            return dflt;
        }

        private static TaskTriggerInfo ParseTrigger(XmlElement el)
        {
            var t = new TaskTriggerInfo();
            string local = el.LocalName;
            t.Kind = local;
            t.Enabled = ChildBool(el, "Enabled", true);
            t.Delay = ChildText(el, "Delay");
            t.StartBoundary = ChildText(el, "StartBoundary");
            t.EndBoundary = ChildText(el, "EndBoundary");
            t.UserId = ChildText(el, "UserId");
            t.StateChange = ChildText(el, "StateChange");
            XmlElement rep = ChildEl(el, "Repetition");
            if (rep != null)
            {
                t.RepetitionInterval = ChildText(rep, "Interval");
                t.RepetitionDuration = ChildText(rep, "Duration");
            }
            string scheduleKind = "";
            if (string.Equals(local, "EventTrigger", StringComparison.OrdinalIgnoreCase))
            {
                t.Subscription = ChildText(el, "Subscription");
                ExtractEventInfo(t.Subscription, out t.LogPath, out t.EventId);
            }
            else if (string.Equals(local, "CalendarTrigger", StringComparison.OrdinalIgnoreCase))
            {
                if (ChildEl(el, "ScheduleByDay") != null) scheduleKind = "每天";
                else if (ChildEl(el, "ScheduleByWeek") != null) scheduleKind = "每周";
                else if (ChildEl(el, "ScheduleByMonth") != null) scheduleKind = "每月";
                else if (ChildEl(el, "ScheduleByMonthDayOfWeek") != null) scheduleKind = "每月指定周";
            }
            t.Human = BuildTriggerHuman(t, local, scheduleKind);
            return t;
        }

        private static void ExtractEventInfo(string sub, out string logs, out string ids)
        {
            logs = ""; ids = "";
            if (string.IsNullOrEmpty(sub)) return;
            var logList = new List<string>();
            var idList = new List<string>();
            foreach (Match m in Regex.Matches(sub, "(?i)\\bPath\\s*=\\s*(?:\"([^\"]+)\"|'([^']+)')"))
            {
                string v = m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value;
                if (!string.IsNullOrEmpty(v) && v != "0" && !logList.Contains(v)) logList.Add(v);
            }
            foreach (Match m in Regex.Matches(sub, "(?i)\\bEventID\\s*(?:=|>)\\s*['\"]?(\\d+)"))
            {
                string v = m.Groups[1].Value;
                if (!idList.Contains(v)) idList.Add(v);
            }
            logs = string.Join(",", logList.ToArray());
            ids = string.Join(",", idList.ToArray());
            if (logs.Length == 0 && ids.Length == 0)
            {
                Match pm = Regex.Match(sub, "(?i)\\bProvider\\s+Name\\s*=\\s*\"([^\"]+)\"");
                if (pm.Success) logs = "Provider:" + pm.Groups[1].Value;
            }
        }

        private static string SessionStateText(string state)
        {
            string s = (state ?? "").Trim();
            if (string.Equals(s, "SessionUnlock", StringComparison.OrdinalIgnoreCase)) return "每次解锁屏幕时触发";
            if (string.Equals(s, "SessionLock", StringComparison.OrdinalIgnoreCase)) return "锁屏时触发";
            if (string.Equals(s, "ConsoleConnect", StringComparison.OrdinalIgnoreCase)) return "控制台连接时触发";
            if (string.Equals(s, "ConsoleDisconnect", StringComparison.OrdinalIgnoreCase)) return "控制台断开时触发";
            if (string.Equals(s, "RemoteConnect", StringComparison.OrdinalIgnoreCase)) return "远程桌面连接时触发";
            if (string.Equals(s, "RemoteDisconnect", StringComparison.OrdinalIgnoreCase)) return "远程桌面断开时触发";
            if (string.Equals(s, "SessionConnect", StringComparison.OrdinalIgnoreCase)) return "会话连接时触发";
            if (string.Equals(s, "SessionDisconnect", StringComparison.OrdinalIgnoreCase)) return "会话断开时触发";
            if (s.Length == 0) return "会话状态变化时触发";
            return "会话状态变化（" + s + "）时触发";
        }

        private static string BuildTriggerHuman(TaskTriggerInfo t, string local, string scheduleKind)
        {
            string baseText;
            switch (local)
            {
                case "BootTrigger": baseText = "开机启动时"; break;
                case "LogonTrigger": baseText = string.IsNullOrEmpty(t.UserId) ? "用户登录时" : ("用户 " + t.UserId + " 登录时"); break;
                case "SessionStateChangeTrigger": baseText = SessionStateText(t.StateChange); break;
                case "IdleTrigger": baseText = "电脑空闲时唤醒"; break;
                case "TimeTrigger":
                    baseText = "定时触发（起始 " + (string.IsNullOrEmpty(t.StartBoundary) ? "未指定" : t.StartBoundary) + "）";
                    break;
                case "CalendarTrigger":
                    baseText = (scheduleKind.Length > 0 ? scheduleKind : "按日历") + "触发（起始 " + (string.IsNullOrEmpty(t.StartBoundary) ? "未指定" : t.StartBoundary) + "）";
                    break;
                case "EventTrigger":
                    if (!string.IsNullOrEmpty(t.EventId)) baseText = "事件触发（日志 " + (t.LogPath.Length > 0 ? t.LogPath : "未标注") + "，EventID " + t.EventId + "）";
                    else if (!string.IsNullOrEmpty(t.LogPath)) baseText = "事件触发（日志 " + t.LogPath + "）";
                    else baseText = "事件触发（自定义订阅）";
                    break;
                case "RegistrationTrigger": baseText = "任务注册时触发"; break;
                default: baseText = "触发器 " + local; break;
            }
            string human = baseText;
            if (!string.IsNullOrEmpty(t.Delay) && !string.Equals(t.Delay, "PT0S", StringComparison.OrdinalIgnoreCase) && !string.Equals(t.Delay, "P0D", StringComparison.OrdinalIgnoreCase))
            {
                if (local == "LogonTrigger") human += "，延迟 " + IsoDurationToText(t.Delay) + " 后拉起";
                else human += "，延迟 " + IsoDurationToText(t.Delay);
            }
            if (!string.IsNullOrEmpty(t.RepetitionInterval) && !string.Equals(t.RepetitionInterval, "PT0S", StringComparison.OrdinalIgnoreCase))
            {
                human += "，每 " + IsoDurationToText(t.RepetitionInterval) + " 重复";
                string dur = t.RepetitionDuration;
                if (string.IsNullOrEmpty(dur) || string.Equals(dur, "P0D", StringComparison.OrdinalIgnoreCase) || string.Equals(dur, "PT0S", StringComparison.OrdinalIgnoreCase)) human += "（无限期）";
                else human += "（持续 " + IsoDurationToText(dur) + "）";
            }
            if (!t.Enabled) human += "（触发器已禁用）";
            return human;
        }

        public static string IsoDurationToText(string iso)
        {
            if (string.IsNullOrWhiteSpace(iso)) return "";
            string raw = iso.Trim();
            Match m = DurationRe.Match(raw);
            if (!m.Success) return raw;
            long w = m.Groups[1].Success ? long.Parse(m.Groups[1].Value) : 0;
            long d = m.Groups[2].Success ? long.Parse(m.Groups[2].Value) : 0;
            long h = m.Groups[3].Success ? long.Parse(m.Groups[3].Value) : 0;
            long mi = m.Groups[4].Success ? long.Parse(m.Groups[4].Value) : 0;
            long s = m.Groups[5].Success ? long.Parse(m.Groups[5].Value) : 0;
            d += w * 7;
            var parts = new List<string>();
            if (d > 0) parts.Add(d + " 天");
            if (h > 0) parts.Add(h + " 小时");
            if (mi > 0) parts.Add(mi + " 分钟");
            if (s > 0) parts.Add(s + " 秒");
            if (parts.Count == 0) return "0 秒";
            return string.Join(" ", parts.ToArray());
        }

        private static TaskActionInfo ParseAction(XmlElement el)
        {
            var a = new TaskActionInfo();
            a.Kind = el.LocalName;
            if (string.Equals(el.LocalName, "Exec", StringComparison.OrdinalIgnoreCase))
            {
                a.Path = ChildText(el, "Command");
                a.Arguments = ChildText(el, "Arguments");
                a.WorkingDirectory = ChildText(el, "WorkingDirectory");
                a.Command = FormatCommand(a.Path, a.Arguments);
                bool hidden = false;
                a.Targets = ExtractTargets(a.Path, a.Arguments, a.WorkingDirectory, out a.HostKind, out hidden);
                a.HiddenHint = hidden || IsHiddenText(a.Arguments);
            }
            else if (string.Equals(el.LocalName, "ComHandler", StringComparison.OrdinalIgnoreCase))
            {
                a.ClassId = ChildText(el, "ClassId");
                a.ComServer = ResolveComServer(a.ClassId);
                a.Command = "COM " + a.ClassId + (a.ComServer.Length > 0 ? " -> " + a.ComServer : "（注册表未解析到服务器）");
                if (a.ComServer.Length > 0)
                {
                    string firstToken; string rest;
                    SplitFirstToken(a.ComServer, out firstToken, out rest);
                    bool hidden = false;
                    string hostKind = "";
                    a.Targets = ExtractTargets(firstToken, rest, "", out hostKind, out hidden);
                    a.HostKind = hostKind.Length > 0 ? hostKind : "comhandler";
                    a.HiddenHint = hidden || IsHiddenText(rest);
                    if (a.Targets.Length == 0 && !string.IsNullOrEmpty(firstToken)) a.Targets = new string[] { NormalizeFilePath(firstToken, "") };
                }
                else { a.HostKind = "comhandler"; }
            }
            else
            {
                a.Command = "";
            }
            return a;
        }

        private static string FormatCommand(string path, string args)
        {
            string p = (path ?? "").Trim();
            if (p.Length == 0) return (args ?? "").Trim();
            string quoted = p;
            if (quoted.IndexOf(' ') >= 0 && !quoted.StartsWith("\"")) quoted = "\"" + quoted + "\"";
            if (string.IsNullOrWhiteSpace(args)) return quoted;
            return quoted + " " + args;
        }

        private static bool IsHiddenText(string text)
        {
            if (string.IsNullOrEmpty(text)) return false;
            return HiddenRe.IsMatch(text);
        }

        private static void SplitFirstToken(string command, out string first, out string rest)
        {
            first = ""; rest = "";
            if (string.IsNullOrEmpty(command)) return;
            string s = command.Trim();
            if (s.StartsWith("\""))
            {
                int q = s.IndexOf('"', 1);
                if (q > 0) { first = s.Substring(1, q - 1); rest = s.Substring(q + 1).Trim(); return; }
            }
            int sp = s.IndexOf(' ');
            if (sp > 0) { first = s.Substring(0, sp); rest = s.Substring(sp + 1).Trim(); }
            else first = s;
        }

        private static List<string> Tokenize(string text)
        {
            var tokens = new List<string>();
            if (string.IsNullOrEmpty(text)) return tokens;
            foreach (Match m in TokenRe.Matches(text))
            {
                if (m.Groups[1].Success) tokens.Add(m.Groups[1].Value);
                else if (m.Groups[2].Success) tokens.Add(m.Groups[2].Value);
                else tokens.Add(m.Groups[3].Value);
            }
            return tokens;
        }

        private static string ExpandVars(string token)
        {
            if (string.IsNullOrEmpty(token)) return "";
            string t = token.Trim();
            try { t = Environment.ExpandEnvironmentVariables(t); } catch { }
            if (t.Length >= 2 && t[0] == '"' && t[t.Length - 1] == '"') t = t.Substring(1, t.Length - 2);
            t = t.Trim();
            if (t.StartsWith("\\\\?\\")) t = t.Substring(4);
            t = t.Replace('/', '\\');
            return t;
        }

        private static string CleanEntryToken(string token)
        {
            string t = ExpandVars(token);
            if (t.Length == 0) return "";
            int comma = t.IndexOf(',');
            if (comma > 0)
            {
                string head = t.Substring(0, comma);
                if (LooksLikeFilePath(head)) t = head;
            }
            return t;
        }

        private static string NormalizeFilePath(string token, string workingDirectory)
        {
            string t = CleanEntryToken(token);
            if (t.Length == 0) return "";
            try
            {
                if (workingDirectory.Length > 0 && !Path.IsPathRooted(t)) t = Path.Combine(workingDirectory, t);
                if (Path.IsPathRooted(t)) t = Path.GetFullPath(t);
            }
            catch { }
            return t;
        }

        private static bool LooksLikeFilePath(string raw)
        {
            if (string.IsNullOrEmpty(raw)) return false;
            string t = raw.Trim();
            if (t.Length == 0) return false;
            string low = t.ToLowerInvariant();
            if (low.StartsWith("http:") || low.StartsWith("https:") || low.StartsWith("shell:") || low.StartsWith("javascript:") || low.StartsWith("vbscript:") || low.StartsWith("ms-settings:")) return false;
            if (t[0] == '-' || (t[0] == '/' && !(t.Length > 2 && t[2] == '\\'))) return false;
            string ext = "";
            try { ext = Path.GetExtension(t.Replace('/', '\\')); } catch { }
            return ext.Length > 0 && TargetExts.Contains(ext);
        }

        private static void AddTarget(List<string> found, string path)
        {
            if (string.IsNullOrEmpty(path)) return;
            foreach (string existing in found) { if (string.Equals(existing, path, StringComparison.OrdinalIgnoreCase)) return; }
            found.Add(path);
        }

        /// <summary>Extract real launch targets from an Exec action; unwraps common script hosts.</summary>
        public static string[] ExtractTargets(string path, string args, string workingDirectory, out string hostKind, out bool hiddenHint)
        {
            hostKind = "";
            hiddenHint = IsHiddenText(args);
            var found = new List<string>();
            string wd = ExpandVars(workingDirectory ?? "");
            string rawPath = ExpandVars(path ?? "");
            if (rawPath.Length == 0) return new string[0];
            // The Command element occasionally carries arguments in the wild.
            string pathHead = rawPath; string pathRest = "";
            if (!ExistsSafe(rawPath) && rawPath.IndexOf(' ') > 0)
            {
                string first; string rest;
                SplitFirstToken(rawPath, out first, out rest);
                if (first.Length > 0 && LooksLikeFilePath(first)) { pathHead = first; pathRest = rest; }
            }
            string baseName = "";
            try { baseName = Path.GetFileName(pathHead).ToLowerInvariant(); } catch { }
            if (WrapperHosts.Contains(baseName))
            {
                hostKind = baseName;
                bool hh = hiddenHint;
                string text = ((args ?? "") + " " + pathRest).Trim();
                ScanTargets(text, wd, found, 0, ref hostKind, ref hh);
                hiddenHint = hh;
            }
            else
            {
                AddTarget(found, NormalizeFilePath(pathHead, wd));
                if (pathRest.Length > 0)
                {
                    string hk2 = "";
                    bool hh = false;
                    ScanTargets(pathRest, wd, found, 1, ref hk2, ref hh);
                }
            }
            return found.ToArray();
        }

        private static bool ExistsSafe(string p) { try { return File.Exists(p); } catch { return false; } }

        private static void ScanTargets(string text, string wd, List<string> found, int depth, ref string hostKind, ref bool hiddenHint)
        {
            if (depth > 2 || string.IsNullOrWhiteSpace(text)) return;
            var tokens = Tokenize(text);
            for (int i = 0; i < tokens.Count; i++)
            {
                string tok = tokens[i];
                if (string.IsNullOrEmpty(tok)) continue;
                string low = tok.ToLowerInvariant();
                if (low == "-encodedcommand" || low == "-enc" || low == "-ec")
                {
                    if (i + 1 < tokens.Count)
                    {
                        try
                        {
                            byte[] bytes = Convert.FromBase64String(tokens[i + 1]);
                            string decoded = Encoding.Unicode.GetString(bytes);
                            ScanTargets(decoded, wd, found, depth + 1, ref hostKind, ref hiddenHint);
                        }
                        catch { }
                        i++;
                    }
                    continue;
                }
                if (low == "-command" || low == "-c")
                {
                    if (i + 1 < tokens.Count)
                    {
                        var rest = new List<string>();
                        for (int j = i + 1; j < tokens.Count; j++) rest.Add(tokens[j]);
                        string restText = string.Join(" ", rest.ToArray());
                        ScanTargets(restText, wd, found, depth + 1, ref hostKind, ref hiddenHint);
                    }
                    break;
                }
                if (low == "-file" || low == "-f")
                {
                    if (i + 1 < tokens.Count) AddTarget(found, NormalizeFilePath(tokens[i + 1], wd));
                    i++;
                    continue;
                }
                if (low == "-windowstyle" || low == "-w")
                {
                    if (i + 1 < tokens.Count && tokens[i + 1].ToLowerInvariant() == "hidden") hiddenHint = true;
                    i++;
                    continue;
                }
                if (low == "-executionpolicy" || low == "-ep" || low == "-exec")
                {
                    i++;
                    continue;
                }
                if (low == "-noexit" || low == "-noprofile" || low == "-nop" || low == "-noninteractive" || low == "-nologo" || low == "-sta" || low == "-mta") continue;
                if (tok.StartsWith("-")) continue;
                if (tok.StartsWith("/") && !(tok.Length > 2 && tok[2] == '\\'))
                {
                    if (low == "/b") hiddenHint = true;
                    continue;
                }
                string cleaned = CleanEntryToken(tok);
                if (cleaned.Length == 0) continue;
                bool nestedCandidate = cleaned.IndexOf(' ') >= 0;
                if (nestedCandidate)
                {
                    string firstWord; string rest;
                    SplitFirstToken(cleaned, out firstWord, out rest);
                    string nestedBase = "";
                    try { nestedBase = Path.GetFileName(firstWord).ToLowerInvariant(); } catch { }
                    if (WrapperHosts.Contains(nestedBase))
                    {
                        hostKind = nestedBase;
                        ScanTargets(rest, wd, found, depth + 1, ref hostKind, ref hiddenHint);
                        continue;
                    }
                }
                string baseName = "";
                try { baseName = Path.GetFileName(cleaned).ToLowerInvariant(); } catch { }
                if (WrapperHosts.Contains(baseName))
                {
                    hostKind = baseName;
                    if (i + 1 < tokens.Count)
                    {
                        var rest = new List<string>();
                        for (int j = i + 1; j < tokens.Count; j++) rest.Add(tokens[j]);
                        string restText = string.Join(" ", rest.ToArray());
                        if (baseName == "cmd.exe") restText = Regex.Replace(restText, "(?i)^\\s*(?:/[dqsc]{1,4}\\s+)*", "");
                        ScanTargets(restText, wd, found, depth + 1, ref hostKind, ref hiddenHint);
                    }
                    break;
                }
                if (LooksLikeFilePath(cleaned)) AddTarget(found, NormalizeFilePath(cleaned, wd));
            }
        }

        private static string ResolveComServer(string classId)
        {
            string id = (classId ?? "").Trim().Trim('{', '}');
            if (id.Length == 0) return "";
            RegistryView[] views = new RegistryView[] { RegistryView.Registry64, RegistryView.Registry32 };
            foreach (RegistryView view in views)
            {
                try
                {
                    using (RegistryKey baseKey = RegistryKey.OpenBaseKey(RegistryHive.ClassesRoot, view))
                    {
                        using (RegistryKey ls = baseKey.OpenSubKey("CLSID\\" + id + "\\LocalServer32"))
                        {
                            if (ls != null)
                            {
                                string v = ls.GetValue("") as string;
                                if (!string.IsNullOrWhiteSpace(v)) return v.Trim();
                            }
                        }
                        using (RegistryKey ip = baseKey.OpenSubKey("CLSID\\" + id + "\\InprocServer32"))
                        {
                            if (ip != null)
                            {
                                string v = ip.GetValue("") as string;
                                if (!string.IsNullOrWhiteSpace(v)) return v.Trim();
                            }
                        }
                    }
                }
                catch { }
            }
            return "";
        }
    }
}
