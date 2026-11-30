using System.Text;

namespace PdfAutoCompress.Core.Tests;

public class FileInspectorTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), $"pac-{Guid.NewGuid():N}");

    public FileInspectorTests() => Directory.CreateDirectory(_dir);

    public void Dispose()
    {
        try
        {
            Directory.Delete(_dir, recursive: true);
        }
        catch { /* best effort */ }

        GC.SuppressFinalize(this);
    }

    private string WritePdf(string name, int paddingBytes, string trailer)
    {
        string path = Path.Combine(_dir, name);
        byte[] padding = new byte[paddingBytes];
        Array.Fill(padding, (byte)'x');
        File.WriteAllBytes(path, [.. padding, .. Encoding.ASCII.GetBytes(trailer)]);
        return path;
    }

    private static string Info(string keywords) =>
        $"1 0 obj\n<</Keywords ({keywords})>>\nendobj\ntrailer\n<</Info 1 0 R>>\n%%EOF";

    [Fact]
    public void IsCompressedWhenMarkerIsInTheTail()
    {
        string path = WritePdf("a.pdf", 10_000, Info(Constants.CompressionMarker));
        Assert.True(FileInspector.IsCompressed(path));
    }

    [Fact]
    public void IsCompressedWhenMarkerIsInLargeFile()
    {
        string path = WritePdf("big.pdf", FileInspector.TailWindowBytes * 4, Info(Constants.CompressionMarker));
        Assert.True(FileInspector.IsCompressed(path));
    }

    [Fact]
    public void IsCompressedWhenMarkerIsInShortFile()
    {
        string path = WritePdf("short.pdf", 0, Constants.CompressionMarker);
        Assert.True(FileInspector.IsCompressed(path));
    }

    [Fact]
    public void IsNotCompressedWhenMarkerIsAbsent()
    {
        string path = WritePdf("b.pdf", 10_000, Info("something else"));
        Assert.False(FileInspector.IsCompressed(path));
    }

    [Fact]
    public void IsNotCompressedWhenFileIsSmallerThanMarker()
    {
        string path = WritePdf("tiny.pdf", 0, "abc");
        Assert.False(FileInspector.IsCompressed(path));
    }

    [Fact]
    public void IsNotCompressedWhenFileDoesNotExist()
    {
        Assert.False(FileInspector.IsCompressed(Path.Combine(_dir, "missing.pdf")));
    }

    [Fact]
    public void IsSamePageCountSkipsCheckWhenGhostscriptIsUnavailable()
    {
        string source = WritePdf("c.pdf", 100, "");
        string output = WritePdf("d.pdf", 50, "");
        Assert.True(FileInspector.IsSamePageCount("not-a-real-gs.exe", source, output));
    }
}
