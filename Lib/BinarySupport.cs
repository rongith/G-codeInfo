using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;

public static class GCodeInfoBinarySupport
{
    private static byte[] InflateRaw(byte[] data, int expectedSize)
    {
        using (MemoryStream input = new MemoryStream(data))
        using (DeflateStream decoder = new DeflateStream(input, CompressionMode.Decompress))
        using (MemoryStream output = new MemoryStream())
        {
            byte[] buffer = new byte[8192];
            int count;
            while ((count = decoder.Read(buffer, 0, buffer.Length)) > 0)
            {
                if (output.Length + count > expectedSize) throw new InvalidDataException("Invalid Deflate block size.");
                output.Write(buffer, 0, count);
            }
            if (output.Length != expectedSize) throw new InvalidDataException("Invalid Deflate block size.");
            return output.ToArray();
        }
    }

    public static byte[] DecompressDeflate(byte[] data, int expectedSize)
    {
        try { return InflateRaw(data, expectedSize); }
        catch
        {
            if (data.Length <= 6) throw;
            byte[] rawData = new byte[data.Length - 6];
            Buffer.BlockCopy(data, 2, rawData, 0, rawData.Length);
            return InflateRaw(rawData, expectedSize);
        }
    }

    private static int ReadBits(byte[] data, ref int bitPosition, int count)
    {
        if (bitPosition + count > data.Length * 8) throw new InvalidDataException("Incomplete Heatshrink data.");
        int value = 0;
        for (int i = 0; i < count; i++)
        {
            value = (value << 1) | ((data[bitPosition >> 3] >> (7 - (bitPosition & 7))) & 1);
            bitPosition++;
        }
        return value;
    }

    public static byte[] DecompressHeatshrink(byte[] data, int expectedSize, int windowBits, int lookaheadBits)
    {
        byte[] output = new byte[expectedSize];
        int bitPosition = 0, outputPosition = 0;
        while (outputPosition < expectedSize)
        {
            if (ReadBits(data, ref bitPosition, 1) == 1)
                output[outputPosition++] = (byte)ReadBits(data, ref bitPosition, 8);
            else
            {
                int distance = ReadBits(data, ref bitPosition, windowBits) + 1;
                int count = ReadBits(data, ref bitPosition, lookaheadBits) + 1;
                if (distance > outputPosition) throw new InvalidDataException("Invalid Heatshrink back-reference.");
                for (int i = 0; i < count && outputPosition < expectedSize; i++)
                {
                    output[outputPosition] = output[outputPosition - distance];
                    outputPosition++;
                }
            }
        }
        return output;
    }

    public static byte[] QoiToPng(byte[] data, int expectedWidth, int expectedHeight)
    {
        if (data.Length < 22 || data[0] != 113 || data[1] != 111 || data[2] != 105 || data[3] != 102)
            throw new InvalidDataException("Invalid QOI thumbnail.");
        int width = (data[4] << 24) | (data[5] << 16) | (data[6] << 8) | data[7];
        int height = (data[8] << 24) | (data[9] << 16) | (data[10] << 8) | data[11];
        if (width != expectedWidth || height != expectedHeight || width <= 0 || height <= 0 || (long)width * height > 16000000)
            throw new InvalidDataException("Invalid QOI thumbnail dimensions.");
        byte[] pixels = new byte[checked(width * height * 4)];
        byte[] index = new byte[64 * 4];
        int r = 0, g = 0, b = 0, a = 255, position = 14, pixel = 0;
        while (pixel < width * height)
        {
            byte op = data[position++];
            if (op == 254)
            {
                r = data[position++]; g = data[position++]; b = data[position++];
            }
            else if (op == 255)
            {
                r = data[position++]; g = data[position++]; b = data[position++]; a = data[position++];
            }
            else if ((op & 192) == 0)
            {
                int slot = (op & 63) * 4; r = index[slot]; g = index[slot + 1]; b = index[slot + 2]; a = index[slot + 3];
            }
            else if ((op & 192) == 64)
            {
                r = (r + ((op >> 4) & 3) - 2) & 255;
                g = (g + ((op >> 2) & 3) - 2) & 255;
                b = (b + (op & 3) - 2) & 255;
            }
            else if ((op & 192) == 128)
            {
                int next = data[position++];
                int dg = (op & 63) - 32;
                r = (r + dg + ((next >> 4) & 15) - 8) & 255;
                g = (g + dg) & 255;
                b = (b + dg + (next & 15) - 8) & 255;
            }
            else
            {
                int run = op & 63;
                for (int i = 0; i <= run && pixel < width * height; i++)
                {
                    int offset = pixel++ * 4;
                    pixels[offset] = (byte)b; pixels[offset + 1] = (byte)g; pixels[offset + 2] = (byte)r; pixels[offset + 3] = (byte)a;
                }
                continue;
            }
            int hash = (r * 3 + g * 5 + b * 7 + a * 11) & 63;
            int indexOffset = hash * 4;
            index[indexOffset] = (byte)r; index[indexOffset + 1] = (byte)g; index[indexOffset + 2] = (byte)b; index[indexOffset + 3] = (byte)a;
            int target = pixel++ * 4;
            pixels[target] = (byte)b; pixels[target + 1] = (byte)g; pixels[target + 2] = (byte)r; pixels[target + 3] = (byte)a;
        }
        using (Bitmap bitmap = new Bitmap(width, height, PixelFormat.Format32bppArgb))
        {
            BitmapData bitmapData = bitmap.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try { Marshal.Copy(pixels, 0, bitmapData.Scan0, pixels.Length); }
            finally { bitmap.UnlockBits(bitmapData); }
            using (MemoryStream stream = new MemoryStream())
            {
                bitmap.Save(stream, ImageFormat.Png);
                return stream.ToArray();
            }
        }
    }
}
