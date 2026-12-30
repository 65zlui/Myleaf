/// Encoding hint remembered when reading a `.tex` file so saves and temporary
/// compile files preserve legacy encodings (e.g. ISO-8859-1 / Latin-1).
enum TextFileEncoding { utf8, latin1 }

class LaTeXDocument {
  final String sourceText;
  final String? filePath;
  final TextFileEncoding encoding;

  const LaTeXDocument({
    this.sourceText = defaultTemplate,
    this.filePath,
    this.encoding = TextFileEncoding.utf8,
  });

  LaTeXDocument copyWith({
    String? sourceText,
    String? filePath,
    bool clearFilePath = false,
    TextFileEncoding? encoding,
  }) {
    return LaTeXDocument(
      sourceText: sourceText ?? this.sourceText,
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      encoding: encoding ?? this.encoding,
    );
  }

  static const String defaultTemplate = r'''\documentclass{article}
\usepackage[utf8]{inputenc}

\title{Untitled Document}
\author{}
\date{\today}

\begin{document}

\maketitle

\section{Introduction}
Hello, LaTeX!

\end{document}''';
}
