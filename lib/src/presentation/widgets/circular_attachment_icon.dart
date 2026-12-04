import 'package:flutter/material.dart';

import '../../domain/circulars/circular.dart';

Icon circularAttachmentIcon(CircularAttachment? attachment) =>
    Icon(switch (attachment?.format) {
      CircularAttachmentFormat.pdf => Icons.picture_as_pdf_outlined,
      CircularAttachmentFormat.xlsx ||
      CircularAttachmentFormat.csv => Icons.table_chart_outlined,
      CircularAttachmentFormat.jpeg ||
      CircularAttachmentFormat.png => Icons.image_outlined,
      CircularAttachmentFormat.zip => Icons.folder_zip_outlined,
      _ => Icons.description_outlined,
    });
