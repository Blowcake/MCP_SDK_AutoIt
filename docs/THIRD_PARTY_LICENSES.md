# Third-Party Licenses and Notices

This project vendors a small number of upstream AutoIt UDF files in
`src/Include/` so the SDK can be built and used without fetching dependencies at
runtime. The copied files retain their original upstream headers and license
notices.

## License Compatibility Summary

The official MCP Python SDK uses the MIT License. This AutoIt SDK vendors two
permissively licensed AutoIt UDF dependencies:

- WinHttp UDF: Apache License 2.0
- JSON UDF: WTFPL Version 2, as stated in the upstream file header

These licenses are permissive and can be distributed together when their original
copyright and license notices are preserved. The Apache License 2.0 notice in the
WinHttp files is intentionally retained.

## WinHttp UDF

- Files:
  - `src/Include/WinHttp.au3`
  - `src/Include/WinHttpConstants.au3`
- Upstream repository:
  - https://github.com/dragana-r/autoit-winhttp
- Imported raw sources:
  - https://raw.githubusercontent.com/dragana-r/autoit-winhttp/master/WinHttp.au3
  - https://raw.githubusercontent.com/dragana-r/autoit-winhttp/master/WinHttpConstants.au3
- Header version:
  - `WinHttp.au3`: `1.6.4.2`
- Copyright holder in file headers:
  - Dragana R. (`trancexx`)
- Header authors:
  - `trancexx`
  - `ProgAndy`
- Public GitHub contributors listed at audit time:
  - `dragana-r`
  - `Danp2` / Dan Pollak
- License:
  - Apache License, Version 2.0
  - https://www.apache.org/licenses/LICENSE-2.0

The relevant upstream license header is embedded in both copied WinHttp files.
It states that the files are licensed under the Apache License, Version 2.0 and
provided on an "AS IS" basis without warranties.

## JSON UDF

- File:
  - `src/Include/JSON.au3`
- Upstream repository:
  - https://github.com/Sylvan86/autoit-json-udf
- Imported raw source:
  - https://raw.githubusercontent.com/Sylvan86/autoit-json-udf/master/JSON.au3
- Header version:
  - `0.5.1`
- Header date:
  - `2025-11-20`
- Header authors:
  - AspirinJunkie
  - Sven Seyfert (SOLVE-SMART)
- Function-level authors recorded in the file:
  - AspirinJunkie
  - Sven Seyfert (SOLVE-SMART) for `_JSON_Unminify` and `_JSON_Minify`
- Public GitHub repository owner/maintainer:
  - `Sylvan86`
- License:
  - WTFPL, Version 2, as stated in the upstream file header
  - http://www.wtfpl.net/

The relevant upstream license header is embedded in the copied `JSON.au3` file.

## Related Audit Notes

- `docs/JSON_UDF_AUDIT.md`
- `docs/WINHTTP_UDF_AUDIT.md`
