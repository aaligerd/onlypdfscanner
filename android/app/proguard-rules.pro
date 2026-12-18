# Optional JPEG2000 dependency referenced by pdfbox-android JPXFilter
-dontwarn com.gemalto.jp2.**

# Keep PDFBox classes and Flutter/Android native bridge intact in release builds
-keep class com.onlypdfscanner.** { *; }
-keep class com.tom_roush.pdfbox.** { *; }
-dontwarn com.tom_roush.pdfbox.**
