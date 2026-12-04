# PDF parsers must not log source tokens, paths or document contents in release.
-keep class com.googlecode.tesseract.android.** { *; }
# Optional PDFBox JPX decoder: rasterization/OCR uses Android PdfRenderer instead.
-dontwarn com.gemalto.jp2.JP2Decoder
-assumenosideeffects class android.util.Log {
    public static *** v(...);
    public static *** d(...);
    public static *** i(...);
    public static *** w(...);
    public static *** e(...);
}
