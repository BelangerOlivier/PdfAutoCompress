using System.Text;

using Serilog;

namespace PdfAutoCompress.Core;

public static class FileInspector
{
    internal const int TailWindowBytes = 256 * 1024;

    private static readonly byte[] MarkerBytes = Encoding.ASCII.GetBytes(Constants.CompressionMarker);

    public static bool IsCompressed(string path)
    {
        try
        {
            using var stream = new FileStream(
                path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            return ContainsMarkerInTail(stream);
        }
        catch
        {
            return false;
        }
    }

    internal static bool ContainsMarkerInTail(Stream stream)
    {
        long window = Math.Min(stream.Length, TailWindowBytes);
        if (window < MarkerBytes.Length) return false;

        stream.Seek(-window, SeekOrigin.End);
        byte[] buffer = new byte[window];
        stream.ReadExactly(buffer);
        return buffer.AsSpan().IndexOf(MarkerBytes) >= 0;
    }

    public static int? GetPageCount(string ghostscriptExe, string path)
        => GhostscriptProcess.GetPageCount(ghostscriptExe, path);

    public static bool IsSamePageCount(string ghostscriptExe, string source, string output)
    {
        int? sourcePageCount = GetPageCount(ghostscriptExe, source);
        if (sourcePageCount is null)
        {
            Log.Warning("Could not read the page count of {File}, skipping the page count check",
                Path.GetFileName(source));
            return true;
        }

        return sourcePageCount == GetPageCount(ghostscriptExe, output);
    }
}
