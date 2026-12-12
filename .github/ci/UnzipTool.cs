// CI 用的最小 unzip 实现。
//
// 为什么需要它：GitHub 的 windows-2022 镜像不再提供 unzip，而
// subosito/flutter-action 在 Windows 上要用 bash 调 `unzip` 解压 Flutter SDK。
// runner 上一定有 .NET Framework 自带的 csc.exe，所以现场编译这个文件即可，
// 不依赖任何外部程序。
//
// 只实现 flutter-action 用到的那部分调用形式：
//   unzip <zip> [-d <dir>]
// 其它选项（-o -q -n 等）忽略。
using System;
using System.IO;
using System.IO.Compression;

class UnzipTool
{
    static int Main(string[] args)
    {
        string zip = null;
        string dest = ".";

        for (int i = 0; i < args.Length; i++)
        {
            string arg = args[i];
            if (arg == "-d" && i + 1 < args.Length)
            {
                dest = args[++i];
                continue;
            }
            if (arg.StartsWith("-"))
            {
                continue;
            }
            if (zip == null)
            {
                zip = arg;
            }
        }

        if (zip == null)
        {
            Console.Error.WriteLine("usage: unzip <zip> [-d dir]");
            return 9;
        }

        try
        {
            Directory.CreateDirectory(dest);
            using (ZipArchive archive = ZipFile.OpenRead(zip))
            {
                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    // 目录条目（以 / 结尾）没有 Name，只建目录。
                    if (string.IsNullOrEmpty(entry.Name))
                    {
                        Directory.CreateDirectory(Path.Combine(dest, entry.FullName));
                        continue;
                    }
                    string target = Path.Combine(dest, entry.FullName);
                    string parent = Path.GetDirectoryName(target);
                    if (!string.IsNullOrEmpty(parent))
                    {
                        Directory.CreateDirectory(parent);
                    }
                    entry.ExtractToFile(target, true);
                }
            }
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.Message);
            return 1;
        }
    }
}
