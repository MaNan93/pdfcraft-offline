# PdfCraft for Rocky Linux 8.10

Unofficial x86_64 offline build of [PdfCraft v0.23.1](https://github.com/storytold/pdfcraft/tree/v0.23.1) for glibc 2.28. Startup update checking is disabled. Optional online features still require a connection.

Download the artifact from [Actions](https://github.com/MaNan93/pdfcraft-offline/actions), unzip it and run the following commands from the extracted directory.

```sh
sha256sum -c SHA256SUMS
tar xzf pdfcraft-rocky8.tar.gz
cd pdfcraft-rocky8
./pdfcraft
```

Use `./pdfcraft-soft` for the bundled Mesa software renderer. A working desktop display is required for either launcher. For headless use run `./pdfcraft-cli info file.pdf`. No root privileges are required.

The workflow builds both binaries from source. See the upstream license and third-party notices in the archive.
