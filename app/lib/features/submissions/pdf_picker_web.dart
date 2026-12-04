import 'dart:async';
import 'dart:js_interop';

import 'pdf_picker_stub.dart' show PickedPdf;

export 'pdf_picker_stub.dart' show PickedPdf;

@JS('document.createElement')
external _JSObject _createElement(String tag);

@JS()
extension type _JSObject(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external void click();
  external void addEventListener(String event, JSFunction listener);
  external _JSFileList? get files;
}

@JS()
extension type _JSFileList(JSObject _) implements JSObject {
  external int get length;
  external _JSFile? item(int index);
}

@JS()
extension type _JSFile(JSObject _) implements JSObject {
  external String get name;
}

@JS('FileReader')
extension type _JSFileReader._(JSObject _) implements JSObject {
  external factory _JSFileReader();
  external void addEventListener(String event, JSFunction listener);
  external void readAsArrayBuffer(_JSFile file);
  external JSArrayBuffer? get result;
}

Future<PickedPdf?> pickPdfFile() async {
  final completer = Completer<PickedPdf?>();
  final input = _createElement('input')
    ..type = 'file'
    ..accept = 'application/pdf,.pdf';

  input.addEventListener(
    'change',
    ((JSAny _) {
      final files = input.files;
      if (files == null || files.length == 0) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final reader = _JSFileReader();
      reader.addEventListener(
        'load',
        ((JSAny _) {
          final buf = reader.result;
          if (buf == null) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final bytes = buf.toDart.asUint8List();
          if (!completer.isCompleted) {
            completer.complete(PickedPdf(name: file.name, bytes: bytes));
          }
        }).toJS,
      );
      reader.addEventListener(
        'error',
        ((JSAny _) {
          if (!completer.isCompleted) completer.complete(null);
        }).toJS,
      );
      reader.readAsArrayBuffer(file);
    }).toJS,
  );

  input.click();
  return completer.future.timeout(const Duration(minutes: 2), onTimeout: () => null);
}
