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
}
