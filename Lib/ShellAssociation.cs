using System.Text;
using System.Runtime.InteropServices;

public static class GCodeInfoShellAssociation
{
    [DllImport("Shlwapi.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    private static extern int AssocQueryString(int flags, int str, string association, string extra, StringBuilder output, ref uint outputLength);

    public static string GetExecutable(string extension)
    {
        uint length = 0;
        AssocQueryString(0, 2, extension, "open", null, ref length);
        if (length == 0) return null;

        StringBuilder output = new StringBuilder((int)length);
        int result = AssocQueryString(0, 2, extension, "open", output, ref length);
        return result >= 0 ? output.ToString() : null;
    }
}
