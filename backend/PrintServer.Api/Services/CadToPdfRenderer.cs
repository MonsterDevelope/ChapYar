using System.Text.RegularExpressions;
using ACadSharp;
using ACadSharp.Entities;
using ACadSharp.IO;
using CSMath;
using SkiaSharp;

namespace PrintServer.Api.Services;

public class CadToPdfRenderer
{
    private record struct Matrix2D(double M11, double M12, double M21, double M22, double Tx, double Ty)
    {
        public static readonly Matrix2D Identity = new(1, 0, 0, 1, 0, 0);

        public (double X, double Y) Transform(double x, double y)
            => (M11 * x + M12 * y + Tx, M21 * x + M22 * y + Ty);

        public Matrix2D Multiply(Matrix2D other)
            => new(
                M11 * other.M11 + M12 * other.M21,
                M11 * other.M12 + M12 * other.M22,
                M21 * other.M11 + M22 * other.M21,
                M21 * other.M12 + M22 * other.M22,
                M11 * other.Tx + M12 * other.Ty + Tx,
                M21 * other.Tx + M22 * other.Ty + Ty
            );

        public static Matrix2D FromInsert(Insert ins)
        {
            var cos = Math.Cos(ins.Rotation);
            var sin = Math.Sin(ins.Rotation);
            var sx = ins.XScale == 0 ? 1 : ins.XScale;
            var sy = ins.YScale == 0 ? 1 : ins.YScale;
            return new Matrix2D(
                cos * sx, -sin * sy,
                sin * sx, cos * sy,
                ins.InsertPoint.X, ins.InsertPoint.Y
            );
        }
    }

    private sealed class DrawSegment
    {
        public List<(double X, double Y)> Points { get; } = [];
        public bool Closed { get; set; }
        public SKColor Color { get; set; } = SKColors.Black;
    }

    private sealed class DrawText
    {
        public double X { get; set; }
        public double Y { get; set; }
        public double Height { get; set; }
        public string Value { get; set; } = string.Empty;
        public SKColor Color { get; set; } = SKColors.Black;
    }

    public void ConvertToPdf(string inputPath, string outputPdfPath)
    {
        var ext = Path.GetExtension(inputPath).ToLowerInvariant();
        CadDocument doc;

        if (ext == ".dxf")
        {
            using var reader = new DxfReader(inputPath);
            doc = reader.Read();
        }
        else
        {
            using var reader = new DwgReader(inputPath);
            doc = reader.Read();
        }

        var segments = new List<DrawSegment>();
        var texts = new List<DrawText>();

        CollectEntities(doc.Entities, Matrix2D.Identity, segments, texts, depth: 0);

        if (segments.Count == 0 && texts.Count == 0)
            throw new InvalidOperationException("هیچ المان قابل ترسیمی در فایل AutoCAD یافت نشد.");

        // Compute bounding box
        var minX = double.PositiveInfinity;
        var minY = double.PositiveInfinity;
        var maxX = double.NegativeInfinity;
        var maxY = double.NegativeInfinity;

        void Expand(double x, double y)
        {
            if (double.IsNaN(x) || double.IsNaN(y) || double.IsInfinity(x) || double.IsInfinity(y)) return;
            if (x < minX) minX = x;
            if (y < minY) minY = y;
            if (x > maxX) maxX = x;
            if (y > maxY) maxY = y;
        }

        foreach (var seg in segments)
            foreach (var p in seg.Points)
                Expand(p.X, p.Y);

        foreach (var t in texts)
            Expand(t.X, t.Y);

        if (double.IsInfinity(minX))
            throw new InvalidOperationException("مختصات نقشه AutoCAD نامعتبر است.");

        var cadW = Math.Max(maxX - minX, 1e-3);
        var cadH = Math.Max(maxY - minY, 1e-3);

        // A4 in PDF points (72 dpi): 595 x 842
        var isLandscape = cadW >= cadH;
        var pageW = isLandscape ? 842f : 595f;
        var pageH = isLandscape ? 595f : 842f;
        const float margin = 28f;

        var drawW = pageW - margin * 2;
        var drawH = pageH - margin * 2;
        var scale = Math.Min(drawW / cadW, drawH / cadH);

        var offsetX = margin + (drawW - cadW * scale) / 2.0;
        var offsetY = margin + (drawH - cadH * scale) / 2.0;

        float MapX(double x) => (float)(offsetX + (x - minX) * scale);
        float MapY(double y) => (float)(pageH - (offsetY + (y - minY) * scale)); // CAD Y-up -> PDF Y-down

        using var pdfStream = File.Create(outputPdfPath);
        using var pdfDoc = SKDocument.CreatePdf(pdfStream);
        using var canvas = pdfDoc.BeginPage(pageW, pageH);

        canvas.Clear(SKColors.White);

        using var strokePaint = new SKPaint
        {
            IsAntialias = true,
            Style = SKPaintStyle.Stroke,
            StrokeWidth = 0.65f,
            StrokeCap = SKStrokeCap.Round,
            StrokeJoin = SKStrokeJoin.Round
        };

        foreach (var seg in segments)
        {
            if (seg.Points.Count < 2) continue;
            strokePaint.Color = seg.Color;
            using var builder = new SKPathBuilder();
            builder.MoveTo(MapX(seg.Points[0].X), MapY(seg.Points[0].Y));
            for (var i = 1; i < seg.Points.Count; i++)
                builder.LineTo(MapX(seg.Points[i].X), MapY(seg.Points[i].Y));
            if (seg.Closed) builder.Close();
            using var path = builder.Detach();
            canvas.DrawPath(path, strokePaint);
        }

        using var typeface = SKTypeface.FromFamilyName("Tahoma") ?? SKTypeface.Default;
        using var textPaint = new SKPaint
        {
            IsAntialias = true,
            Style = SKPaintStyle.Fill
        };

        foreach (var t in texts)
        {
            if (string.IsNullOrWhiteSpace(t.Value)) continue;
            var fontSize = (float)Math.Clamp(t.Height * scale, 4.5, 28.0);
            using var font = new SKFont(typeface, fontSize);
            textPaint.Color = t.Color;
            canvas.DrawText(t.Value, MapX(t.X), MapY(t.Y), SKTextAlign.Left, font, textPaint);
        }

        pdfDoc.EndPage();
        pdfDoc.Close();
    }

    private void CollectEntities(
        IEnumerable<Entity> entities,
        Matrix2D transform,
        List<DrawSegment> segments,
        List<DrawText> texts,
        int depth)
    {
        if (depth > 8) return;

        foreach (var entity in entities)
        {
            if (entity.IsInvisible) continue;
            if (entity.Layer is not null && !entity.Layer.IsOn) continue;

            var color = ResolvePrintableColor(entity);

            switch (entity)
            {
                case Line line:
                {
                    var seg = new DrawSegment { Color = color };
                    seg.Points.Add(transform.Transform(line.StartPoint.X, line.StartPoint.Y));
                    seg.Points.Add(transform.Transform(line.EndPoint.X, line.EndPoint.Y));
                    segments.Add(seg);
                    break;
                }

                case LwPolyline lw when lw.Vertices.Count >= 2:
                {
                    var seg = new DrawSegment { Color = color, Closed = lw.IsClosed };
                    var count = lw.Vertices.Count;
                    for (var i = 0; i < count; i++)
                    {
                        var v1 = lw.Vertices[i];
                        seg.Points.Add(transform.Transform(v1.Location.X, v1.Location.Y));

                        if (Math.Abs(v1.Bulge) > 1e-6 && (i + 1 < count || lw.IsClosed))
                        {
                            var v2 = lw.Vertices[(i + 1) % count];
                            AddBulgeArc(seg, v1.Location, v2.Location, v1.Bulge, transform);
                        }
                    }
                    segments.Add(seg);
                    break;
                }

                case Polyline2D poly2d when poly2d.Vertices.Count >= 2:
                {
                    var seg = new DrawSegment { Color = color, Closed = poly2d.IsClosed };
                    foreach (var v in poly2d.Vertices)
                        seg.Points.Add(transform.Transform(v.Location.X, v.Location.Y));
                    segments.Add(seg);
                    break;
                }

                case Polyline3D poly3d when poly3d.Vertices.Count >= 2:
                {
                    var seg = new DrawSegment { Color = color, Closed = poly3d.IsClosed };
                    foreach (var v in poly3d.Vertices)
                        seg.Points.Add(transform.Transform(v.Location.X, v.Location.Y));
                    segments.Add(seg);
                    break;
                }

                case Arc arc:
                {
                    var seg = new DrawSegment { Color = color };
                    var start = arc.StartAngle;
                    var end = arc.EndAngle;
                    if (end <= start) end += Math.PI * 2;
                    const int steps = 36;
                    for (var i = 0; i <= steps; i++)
                    {
                        var a = start + (end - start) * i / steps;
                        var px = arc.Center.X + arc.Radius * Math.Cos(a);
                        var py = arc.Center.Y + arc.Radius * Math.Sin(a);
                        seg.Points.Add(transform.Transform(px, py));
                    }
                    segments.Add(seg);
                    break;
                }

                case Circle circle:
                {
                    var seg = new DrawSegment { Color = color, Closed = true };
                    const int steps = 48;
                    for (var i = 0; i < steps; i++)
                    {
                        var a = Math.PI * 2 * i / steps;
                        var px = circle.Center.X + circle.Radius * Math.Cos(a);
                        var py = circle.Center.Y + circle.Radius * Math.Sin(a);
                        seg.Points.Add(transform.Transform(px, py));
                    }
                    segments.Add(seg);
                    break;
                }

                case Ellipse ellipse:
                {
                    var seg = new DrawSegment { Color = color, Closed = Math.Abs(ellipse.EndParameter - ellipse.StartParameter) >= Math.PI * 1.99 };
                    var majorX = ellipse.MajorAxisEndPoint.X;
                    var majorY = ellipse.MajorAxisEndPoint.Y;
                    var minorX = -majorY * ellipse.RadiusRatio;
                    var minorY = majorX * ellipse.RadiusRatio;
                    const int steps = 48;
                    for (var i = 0; i <= steps; i++)
                    {
                        var t = ellipse.StartParameter + (ellipse.EndParameter - ellipse.StartParameter) * i / steps;
                        var px = ellipse.Center.X + majorX * Math.Cos(t) + minorX * Math.Sin(t);
                        var py = ellipse.Center.Y + majorY * Math.Cos(t) + minorY * Math.Sin(t);
                        seg.Points.Add(transform.Transform(px, py));
                    }
                    segments.Add(seg);
                    break;
                }

                case Spline spline:
                {
                    var pts = spline.FitPoints.Count >= 2 ? spline.FitPoints : spline.ControlPoints;
                    if (pts.Count >= 2)
                    {
                        var seg = new DrawSegment { Color = color, Closed = spline.IsClosed };
                        foreach (var p in pts)
                            seg.Points.Add(transform.Transform(p.X, p.Y));
                        segments.Add(seg);
                    }
                    break;
                }

                case Solid solid:
                {
                    var seg = new DrawSegment { Color = color, Closed = true };
                    seg.Points.Add(transform.Transform(solid.FirstCorner.X, solid.FirstCorner.Y));
                    seg.Points.Add(transform.Transform(solid.SecondCorner.X, solid.SecondCorner.Y));
                    seg.Points.Add(transform.Transform(solid.FourthCorner.X, solid.FourthCorner.Y));
                    seg.Points.Add(transform.Transform(solid.ThirdCorner.X, solid.ThirdCorner.Y));
                    segments.Add(seg);
                    break;
                }

                case TextEntity txt when !string.IsNullOrWhiteSpace(txt.Value):
                {
                    var (x, y) = transform.Transform(txt.InsertPoint.X, txt.InsertPoint.Y);
                    texts.Add(new DrawText { X = x, Y = y, Height = txt.Height, Value = txt.Value.Trim(), Color = color });
                    break;
                }

                case MText mtxt when !string.IsNullOrWhiteSpace(mtxt.Value):
                {
                    var (x, y) = transform.Transform(mtxt.InsertPoint.X, mtxt.InsertPoint.Y);
                    var cleaned = CleanMText(mtxt.Value);
                    if (!string.IsNullOrWhiteSpace(cleaned))
                        texts.Add(new DrawText { X = x, Y = y, Height = mtxt.Height, Value = cleaned, Color = color });
                    break;
                }

                case Insert insert when insert.Block?.Entities is not null:
                {
                    var childTransform = transform.Multiply(Matrix2D.FromInsert(insert));
                    CollectEntities(insert.Block.Entities, childTransform, segments, texts, depth + 1);
                    break;
                }

                case Dimension dim when dim.Block?.Entities is not null:
                {
                    CollectEntities(dim.Block.Entities, transform, segments, texts, depth + 1);
                    break;
                }
            }
        }
    }

    private static void AddBulgeArc(DrawSegment seg, XY p1, XY p2, double bulge, Matrix2D transform)
    {
        var dx = p2.X - p1.X;
        var dy = p2.Y - p1.Y;
        var dist = Math.Sqrt(dx * dx + dy * dy);
        if (dist < 1e-9) return;

        var theta = 4.0 * Math.Atan(bulge);
        var radius = dist / (2.0 * Math.Sin(Math.Abs(theta) / 2.0));
        var midX = (p1.X + p2.X) / 2.0;
        var midY = (p1.Y + p2.Y) / 2.0;
        var sagittaOffset = radius * Math.Cos(theta / 2.0) * (bulge >= 0 ? 1 : -1);
        var nx = -dy / dist;
        var ny = dx / dist;
        var cx = midX + nx * sagittaOffset;
        var cy = midY + ny * sagittaOffset;

        var startAngle = Math.Atan2(p1.Y - cy, p1.X - cx);
        const int steps = 12;
        for (var i = 1; i < steps; i++)
        {
            var a = startAngle + theta * i / steps;
            seg.Points.Add(transform.Transform(cx + radius * Math.Cos(a), cy + radius * Math.Sin(a)));
        }
    }

    private static string CleanMText(string raw)
    {
        var s = raw.Replace(@"\P", " ").Replace(@"\~", " ");
        s = Regex.Replace(s, @"\\[A-Za-z][^;]*;", string.Empty);
        s = s.Replace("{", string.Empty).Replace("}", string.Empty);
        return s.Trim();
    }

    private static SKColor ResolvePrintableColor(Entity entity)
    {
        var c = entity.Color.IsByLayer && entity.Layer is not null ? entity.Layer.Color : entity.Color;
        if (c.IsTrueColor)
        {
            var sk = new SKColor(c.R, c.G, c.B);
            return EnsureDarkEnoughForWhitePaper(sk);
        }

        // Standard AutoCAD Color Index (ACI) mapping for crisp printing on white paper
        return c.Index switch
        {
            1 => new SKColor(200, 30, 30),   // Red
            2 => new SKColor(180, 120, 0),   // Yellow -> Dark Amber (readable on white)
            3 => new SKColor(20, 130, 40),   // Green
            4 => new SKColor(0, 130, 150),   // Cyan
            5 => new SKColor(25, 70, 185),   // Blue
            6 => new SKColor(150, 30, 150),  // Magenta
            7 => SKColors.Black,             // White/Black -> Black on paper
            8 => new SKColor(90, 90, 90),    // Dark Gray
            9 => new SKColor(130, 130, 130), // Light Gray
            _ => SKColors.Black
        };
    }

    private static SKColor EnsureDarkEnoughForWhitePaper(SKColor color)
    {
        var luminance = 0.299 * color.Red + 0.587 * color.Green + 0.114 * color.Blue;
        return luminance > 215 ? SKColors.Black : color;
    }
}
