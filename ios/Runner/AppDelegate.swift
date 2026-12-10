import EventKit
import EventKitUI
import Flutter
import MessageUI
import Security
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let calendarExport = CalendarExport()
  private let taxiSms = TaxiSmsComposer()
  private let bookPdfExport = BookPdfExport()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let calendarChannel = FlutterMethodChannel(
      name: "kp_sk/calendar", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    calendarChannel.setMethodCallHandler { [calendarExport = self.calendarExport] call, result in
      calendarExport.handle(call, result: result)
    }
    let bookPdfChannel = FlutterMethodChannel(
      name: "kp_sk/book_pdf", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    bookPdfChannel.setMethodCallHandler { [bookPdfExport = self.bookPdfExport] call, result in
      bookPdfExport.handle(call, result: result)
    }
    let smsChannel = FlutterMethodChannel(
      name: "kp_sk/taxi_sms", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    smsChannel.setMethodCallHandler { [taxiSms = self.taxiSms] call, result in
      taxiSms.handle(call, result: result)
    }
    let notifications = FlutterMethodChannel(
      name: "kp_sk/notification_settings", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    notifications.setMethodCallHandler { call, result in
      guard call.method == "openSettings" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let path: String
      if #available(iOS 15.4, *) {
        path = UIApplication.openNotificationSettingsURLString
      } else {
        path = UIApplication.openSettingsURLString
      }
      guard let url = URL(string: path) else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:], completionHandler: { result($0) })
      }
    }
    let channel = FlutterMethodChannel(
      name: "kp_sk/session", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard let arguments = call.arguments as? [String: Any],
        let origin = arguments["origin"] as? String
      else {
        result(FlutterError(code: "session_storage", message: "Missing backend origin.", details: nil))
        return
      }
      let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "kp_sk_session",
        kSecAttrAccount as String: origin,
      ]
      switch call.method {
      case "read":
        var readQuery = query
        readQuery[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(readQuery as CFDictionary, &item)
        if status == errSecItemNotFound {
          result(nil)
        } else if status == errSecSuccess,
          let data = item as? Data,
          let cookie = String(data: data, encoding: .utf8)
        {
          result(cookie)
        } else {
          result(Self.sessionStorageError)
        }
      case "write":
        var status: OSStatus
        if let cookie = arguments["cookie"] as? String {
          let attributes = [
            kSecValueData as String: Data(cookie.utf8),
          ]
          status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
          if status == errSecItemNotFound {
            var entry = query
            entry[kSecValueData as String] = Data(cookie.utf8)
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(entry as CFDictionary, nil)
          }
        } else {
          status = SecItemDelete(query as CFDictionary)
          if status == errSecItemNotFound { status = errSecSuccess }
        }
        result(status == errSecSuccess ? nil : Self.sessionStorageError)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static var sessionStorageError: FlutterError {
    FlutterError(code: "session_storage", message: "Could not access the saved session.", details: nil)
  }
}

private final class BookPdfExport: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "save" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let path = call.arguments as? String else { return fail(result) }
    DispatchQueue.main.async {
      let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
      let directory = file.deletingLastPathComponent()
      let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        .first?.resolvingSymlinksInPath()
      let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      var host = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      while let presented = host?.presentedViewController, !presented.isBeingDismissed {
        host = presented
      }
      guard self.pending == nil, directory.deletingLastPathComponent().path == cache?.path,
        directory.lastPathComponent.hasPrefix("kp-pdf-export-"),
        file.pathExtension == "pdf", FileManager.default.isReadableFile(atPath: file.path),
        let presenter = host, presenter.viewIfLoaded?.window != nil
      else { return self.fail(result) }
      let picker: UIDocumentPickerViewController
      if #available(iOS 14.0, *) {
        picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
      } else {
        picker = UIDocumentPickerViewController(url: file, in: .exportToService)
      }
      self.pending = result
      picker.delegate = self
      picker.isModalInPresentation = true
      presenter.present(picker, animated: true)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController,
                      didPickDocumentsAt urls: [URL]) {
    finish(!urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(false)
  }

  private func finish(_ exported: Bool) {
    let result = pending
    pending = nil
    result?(exported)
  }

  private func fail(_ result: FlutterResult) {
    result(FlutterError(code: "book_pdf_export", message: "Could not save PDF.", details: nil))
  }
}

private final class TaxiSmsComposer: NSObject, MFMessageComposeViewControllerDelegate {
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "compose" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: String],
      let recipient = arguments["recipient"],
      recipient.range(of: "^[+][0-9]{7,15}$", options: .regularExpression) != nil,
      let body = arguments["body"], !body.isEmpty
    else {
      result(false)
      return
    }
    DispatchQueue.main.async {
      guard MFMessageComposeViewController.canSendText() else {
        result(false)
        return
      }
      let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      var host = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      while let presented = host?.presentedViewController, !presented.isBeingDismissed {
        host = presented
      }
      guard let presenter = host, presenter.viewIfLoaded?.window != nil else {
        result(false)
        return
      }
      if presenter is MFMessageComposeViewController {
        result(true)
        return
      }
      let composer = MFMessageComposeViewController()
      composer.recipients = [recipient]
      composer.body = body
      composer.messageComposeDelegate = self
      presenter.present(composer, animated: true)
      result(true)
    }
  }

  func messageComposeViewController(
    _ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult
  ) {
    controller.dismiss(animated: true)
  }
}

private final class CalendarExport: NSObject, EKEventEditViewDelegate {
  private let store = EKEventStore()

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "compose":
      guard let data = call.arguments as? [String: Any], let event = event(from: data) else {
        return fail(result)
      }
      if #available(iOS 17.0, *) {
        presentEditor(event, result: result)
      } else {
        requestAccess { granted in
          if granted {
            self.presentEditor(event, result: result)
          } else {
            result(false)
          }
        }
      }
    case "addAll":
      guard let data = call.arguments as? [String: Any],
        let records = data["events"] as? [[String: Any]], !records.isEmpty
      else { return fail(result) }
      requestAccess { granted in
        guard granted, let calendar = self.store.defaultCalendarForNewEvents else {
          return self.fail(result)
        }
        let events = records.compactMap(self.event(from:))
        guard records.count == events.count else { return self.fail(result) }
        do {
          for event in events {
            event.calendar = calendar
            try self.store.save(event, span: .thisEvent, commit: false)
          }
          try self.store.commit()
          result(events.count)
        } catch {
          self.store.reset()
          result(FlutterError(
            code: "calendar_write_uncertain", message: "Calendar could not confirm all writes.",
            details: nil))
        }
      }
    case "shareFile":
      guard let contents = call.arguments as? String, let host = presenter()
      else { return fail(result) }
      shareFile(contents, host: host, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func requestAccess(_ finished: @escaping (Bool) -> Void) {
    let finishOnMain: (Bool, Error?) -> Void = { granted, _ in
      DispatchQueue.main.async { finished(granted) }
    }
    if #available(iOS 17.0, *) {
      store.requestWriteOnlyAccessToEvents(completion: finishOnMain)
    } else {
      store.requestAccess(to: .event, completion: finishOnMain)
    }
  }

  private func event(from data: [String: Any]) -> EKEvent? {
    guard let title = data["title"] as? String, let start = data["start"] as? NSNumber,
      let end = data["end"] as? NSNumber, end.doubleValue > start.doubleValue
    else { return nil }
    let event = EKEvent(eventStore: store)
    event.title = title
    event.notes = data["description"] as? String
    event.location = data["location"] as? String
    event.startDate = Date(timeIntervalSince1970: start.doubleValue / 1000)
    event.endDate = Date(timeIntervalSince1970: end.doubleValue / 1000)
    event.timeZone = TimeZone(secondsFromGMT: 0)
    return event
  }

  private func presentEditor(_ event: EKEvent, result: @escaping FlutterResult) {
    guard let host = presenter() else { return fail(result) }
    let editor = EKEventEditViewController()
    editor.eventStore = store
    editor.event = event
    editor.editViewDelegate = self
    host.present(editor, animated: true)
    result(true)
  }

  func eventEditViewController(
    _ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction
  ) {
    controller.dismiss(animated: true)
  }

  private func shareFile(_ contents: String, host: UIViewController, result: @escaping FlutterResult) {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      let file = directory.appendingPathComponent("knudepunkt-programme.ics")
      try contents.write(to: file, atomically: true, encoding: .utf8)
      let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
      sheet.completionWithItemsHandler = { _, _, _, _ in
        try? FileManager.default.removeItem(at: directory)
      }
      if let popover = sheet.popoverPresentationController {
        popover.sourceView = host.view
        popover.sourceRect = CGRect(
          x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
      }
      host.present(sheet, animated: true)
      result(true)
    } catch {
      try? FileManager.default.removeItem(at: directory)
      fail(result)
    }
  }

  private func presenter() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var controller = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
    while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
      controller = presented
    }
    return controller
  }

  private func fail(_ result: FlutterResult) {
    result(FlutterError(code: "calendar_export", message: "Could not export the programme.", details: nil))
  }
}
