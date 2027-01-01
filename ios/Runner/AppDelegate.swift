import CoreBluetooth
import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AirohaNativePlugin") {
      AirohaNativePlugin.register(with: registrar)
    }
  }
}

/// Native iOS CoreBluetooth BLE GATT RACE transport & UIDocumentPicker file bridge
/// for Airoha AB1563E / AB1562AE / AB1571AM (TigerBuilder / FlyCC) earbuds.
final class AirohaNativePlugin: NSObject, FlutterPlugin, FlutterStreamHandler,
  CBCentralManagerDelegate, CBPeripheralDelegate, UIDocumentPickerDelegate
{
  private static let methodChannelName = "com.tigerpods.studio/native"
  private static let eventChannelName = "com.tigerpods.studio/rx_events"

  // Verified Airoha RACE BLE GATT UUIDs (FlyCC UuidTable.java)
  private let airohaServiceUUID = CBUUID(string: "5052494D-2DAB-0341-6972-6F6861424C45")
  private let airohaTxUUID = CBUUID(string: "43484152-2DAB-3241-6972-6F6861424C45")
  private let airohaRxUUID = CBUUID(string: "43484152-2DAB-3141-6972-6F6861424C45")

  private var eventSink: FlutterEventSink?
  private var centralManager: CBCentralManager?
  private var discoveredPeripherals: [String: CBPeripheral] = [:]
  private var activePeripheral: CBPeripheral?
  private var txCharacteristic: CBCharacteristic?
  private var rxCharacteristic: CBCharacteristic?

  private var pendingPermResult: FlutterResult?
  private var pendingConnectResult: FlutterResult?
  private var pendingConnectId: String?

  // Queued BLE chunk writer for reliable 269-byte FOTA page writes over CoreBluetooth
  private var writeQueue: [Data] = []
  private var pendingWriteResult: FlutterResult?
  private var isWritingWithResponse = false

  // Document picker callbacks
  private var pendingPickResult: FlutterResult?
  private var pendingSaveResult: FlutterResult?
  private var pendingSavePath: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = AirohaNativePlugin()
    let methodChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: registrar.messenger()
    )
    let eventChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  private func emit(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(payload)
    }
  }

  private func ensureCentral() -> CBCentralManager {
    if let existing = centralManager {
      return existing
    }
    let mgr = CBCentralManager(delegate: self, queue: .main)
    centralManager = mgr
    return mgr
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformInfo":
      result([
        "platform": "ios",
        "sdkInt": 0,
        "supportsSpp": false,
        "supportsBle": true,
      ])

    case "requestPermissions":
      let mgr = ensureCentral()
      if mgr.state == .poweredOn {
        result(true)
      } else if mgr.state == .unauthorized || mgr.state == .unsupported {
        result(false)
      } else {
        pendingPermResult = result
      }

    case "getPairedDevices":
      let mgr = ensureCentral()
      guard mgr.state == .poweredOn else {
        result([Any]())
        return
      }
      // Crucial on iOS: already-connected audio earbuds may stop advertising BLE,
      // so retrieve peripherals connected at the system level holding Airoha's GATT service!
      let connected = mgr.retrieveConnectedPeripherals(withServices: [airohaServiceUUID])
      var items: [[String: Any]] = []
      for p in connected {
        let id = p.identifier.uuidString
        discoveredPeripherals[id] = p
        items.append([
          "id": id,
          "name": p.name ?? "悦虎 Airoha BLE (\(id.prefix(8)))",
          "address": id,
          "rssi": -45,
          "transport": "ble",
          "bonded": true,
          "hasAirohaUuid": true,
          "isAudio": true,
        ])
      }
      result(items)

    case "startScan":
      let mgr = ensureCentral()
      guard mgr.state == .poweredOn else {
        result(FlutterError(code: "BT_DISABLED", message: "请先在 iOS 设置中开启蓝牙并允许应用访问蓝牙", details: nil))
        return
      }
      // First emit system-connected Airoha BLE peripherals
      for p in mgr.retrieveConnectedPeripherals(withServices: [airohaServiceUUID]) {
        let id = p.identifier.uuidString
        discoveredPeripherals[id] = p
        emit([
          "type": "deviceFound",
          "id": id,
          "name": p.name ?? "悦虎 Airoha BLE (\(id.prefix(8)))",
          "address": id,
          "rssi": -45,
          "transport": "ble",
          "bonded": true,
          "hasAirohaUuid": true,
        ])
      }
      mgr.scanForPeripherals(
        withServices: nil,
        options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
      )
      result(true)

    case "stopScan":
      centralManager?.stopScan()
      result(true)

    case "connect":
      guard let args = call.arguments as? [String: Any],
            let id = args["id"] as? String
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "缺少设备标识符", details: nil))
        return
      }
      connectBle(id: id, result: result)

    case "write":
      guard let args = call.arguments as? [String: Any],
            let typed = args["data"] as? FlutterStandardTypedData
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "缺少写入字节数据", details: nil))
        return
      }
      writeBle(data: typed.data, result: result)

    case "disconnect":
      disconnectCurrent(notifyDart: false)
      result(true)

    case "pickFile":
      presentFilePicker(result: result)

    case "saveFile":
      guard let args = call.arguments as? [String: Any],
            let name = args["name"] as? String,
            let typed = args["data"] as? FlutterStandardTypedData ?? args["bytes"] as? FlutterStandardTypedData
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "缺少保存文件参数", details: nil))
        return
      }
      presentFileExporter(name: name, data: typed.data, result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func connectBle(id: String, result: @escaping FlutterResult) {
    let mgr = ensureCentral()
    mgr.stopScan()
    disconnectCurrent(notifyDart: false)

    var target = discoveredPeripherals[id]
    if target == nil, let uuid = UUID(uuidString: id) {
      target = mgr.retrievePeripherals(withIdentifiers: [uuid]).first
      if let found = target {
        discoveredPeripherals[id] = found
      }
    }
    guard let peripheral = target else {
      result(FlutterError(code: "NOT_FOUND", message: "未找到该 BLE 设备，请重新扫描", details: nil))
      return
    }
    pendingConnectId = id
    pendingConnectResult = result
    activePeripheral = peripheral
    peripheral.delegate = self
    mgr.connect(peripheral, options: nil)

    DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
      guard let self = self,
            let cb = self.pendingConnectResult,
            self.pendingConnectId == id
      else { return }
      self.pendingConnectResult = nil
      self.pendingConnectId = nil
      self.disconnectCurrent(notifyDart: false)
      cb(FlutterError(code: "TIMEOUT", message: "iOS BLE GATT 连接超时，请确认两只耳机均已取出充电仓", details: nil))
    }
  }

  private func writeBle(data: Data, result: @escaping FlutterResult) {
    guard let peripheral = activePeripheral,
          let tx = txCharacteristic
    else {
      result(FlutterError(code: "NOT_CONNECTED", message: "BLE GATT 未连接", details: nil))
      return
    }
    if pendingWriteResult != nil {
      result(FlutterError(code: "WRITE_BUSY", message: "上一帧正在发送中", details: nil))
      return
    }

    let canWriteWithoutResp = tx.properties.contains(.writeWithoutResponse) && !tx.properties.contains(.write)
    let writeType: CBCharacteristicWriteType = canWriteWithoutResp ? .withoutResponse : .withResponse
    let maxLen = max(20, peripheral.maximumWriteValueLength(for: writeType))

    var chunks: [Data] = []
    var offset = 0
    while offset < data.count {
      let end = min(offset + maxLen, data.count)
      chunks.append(data.subdata(in: offset..<end))
      offset = end
    }

    if writeType == .withoutResponse {
      for chunk in chunks {
        peripheral.writeValue(chunk, for: tx, type: .withoutResponse)
      }
      result(true)
    } else {
      writeQueue = chunks
      pendingWriteResult = result
      isWritingWithResponse = true
      flushNextWriteChunk()
    }
  }

  private func flushNextWriteChunk() {
    guard let peripheral = activePeripheral,
          let tx = txCharacteristic
    else {
      let cb = pendingWriteResult
      pendingWriteResult = nil
      writeQueue.removeAll()
      isWritingWithResponse = false
      cb?(FlutterError(code: "DISCONNECTED", message: "发送途中 BLE 已断开", details: nil))
      return
    }
    if writeQueue.isEmpty {
      let cb = pendingWriteResult
      pendingWriteResult = nil
      isWritingWithResponse = false
      cb?(true)
      return
    }
    let next = writeQueue.removeFirst()
    peripheral.writeValue(next, for: tx, type: .withResponse)
  }

  private func disconnectCurrent(notifyDart: Bool, reason: String = "BLE 已断开") {
    if let p = activePeripheral {
      centralManager?.cancelPeripheralConnection(p)
    }
    let hadActive = activePeripheral != nil && txCharacteristic != nil
    activePeripheral = nil
    txCharacteristic = nil
    rxCharacteristic = nil
    writeQueue.removeAll()
    if let wcb = pendingWriteResult {
      pendingWriteResult = nil
      wcb(FlutterError(code: "DISCONNECTED", message: reason, details: nil))
    }
    if notifyDart && hadActive {
      emit(["type": "disconnected", "reason": reason])
    }
  }

  // MARK: - CBCentralManagerDelegate

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if let permCb = pendingPermResult {
      pendingPermResult = nil
      permCb(central.state == .poweredOn)
    }
  }

  func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    let id = peripheral.identifier.uuidString
    let advUuids = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
    let isAiroha = advUuids.contains(airohaServiceUUID)
    let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
    if !isAiroha && (name == nil || name!.isEmpty) {
      return
    }
    discoveredPeripherals[id] = peripheral
    emit([
      "type": "deviceFound",
      "id": id,
      "name": name ?? "悦虎 Airoha BLE (\(id.prefix(8)))",
      "address": id,
      "rssi": RSSI.intValue,
      "transport": "ble",
      "bonded": isAiroha,
      "hasAirohaUuid": isAiroha,
    ])
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    peripheral.discoverServices([airohaServiceUUID])
  }

  func centralManager(
    _ central: CBCentralManager,
    didFailToConnect peripheral: CBPeripheral,
    error: Error?
  ) {
    if let cb = pendingConnectResult {
      pendingConnectResult = nil
      pendingConnectId = nil
      cb(FlutterError(code: "CONNECT_FAILED", message: error?.localizedDescription ?? "iOS BLE 连接失败", details: nil))
    }
  }

  func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: Error?
  ) {
    if let cb = pendingConnectResult {
      pendingConnectResult = nil
      pendingConnectId = nil
      cb(FlutterError(code: "DISCONNECTED", message: error?.localizedDescription ?? "握手期间断开", details: nil))
      return
    }
    if peripheral.identifier == activePeripheral?.identifier {
      disconnectCurrent(notifyDart: true, reason: error?.localizedDescription ?? "BLE 链路断开")
    }
  }

  // MARK: - CBPeripheralDelegate

  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    if let err = error {
      failPendingConnect("服务发现错误: \(err.localizedDescription)")
      return
    }
    guard let svc = peripheral.services?.first(where: { $0.uuid == airohaServiceUUID }) else {
      failPendingConnect("该设备未暴露洛达 Airoha RACE BLE GATT 服务 (5052494D)")
      return
    }
    peripheral.discoverCharacteristics([airohaTxUUID, airohaRxUUID], for: svc)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    if let err = error {
      failPendingConnect("特征值发现失败: \(err.localizedDescription)")
      return
    }
    let chars = service.characteristics ?? []
    txCharacteristic = chars.first(where: { $0.uuid == airohaTxUUID })
    rxCharacteristic = chars.first(where: { $0.uuid == airohaRxUUID })
    guard txCharacteristic != nil, let rx = rxCharacteristic else {
      failPendingConnect("未找到 Airoha RACE TX/RX 特征值")
      return
    }
    peripheral.setNotifyValue(true, for: rx)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateNotificationStateFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    if let err = error {
      failPendingConnect("开启 RACE RX 通知失败: \(err.localizedDescription)")
      return
    }
    if characteristic.uuid == airohaRxUUID, let cb = pendingConnectResult {
      pendingConnectResult = nil
      pendingConnectId = nil
      let mtu = peripheral.maximumWriteValueLength(for: .withResponse)
      cb([
        "ok": true,
        "transport": "ble",
        "mtu": mtu,
        "name": peripheral.name ?? "悦虎 Airoha BLE",
      ])
    }
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard error == nil,
          characteristic.uuid == airohaRxUUID,
          let value = characteristic.value
    else { return }
    emit([
      "type": "rx",
      "data": FlutterStandardTypedData(bytes: value),
    ])
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didWriteValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    if let err = error {
      let cb = pendingWriteResult
      pendingWriteResult = nil
      writeQueue.removeAll()
      isWritingWithResponse = false
      cb?(FlutterError(code: "WRITE_ERROR", message: err.localizedDescription, details: nil))
      return
    }
    if isWritingWithResponse {
      flushNextWriteChunk()
    }
  }

  private func failPendingConnect(_ message: String) {
    let cb = pendingConnectResult
    pendingConnectResult = nil
    pendingConnectId = nil
    disconnectCurrent(notifyDart: false)
    cb?(FlutterError(code: "CONNECT_FAILED", message: message, details: nil))
  }

  // MARK: - UIDocumentPicker File Import / Export

  private func activeViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
      if let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
        var top = root
        while let presented = top.presentedViewController {
          top = presented
        }
        return top
      }
    }
    return nil
  }

  private func presentFilePicker(result: @escaping FlutterResult) {
    guard let vc = activeViewController() else {
      result(FlutterError(code: "NO_UI", message: "无法获取当前视图控制器", details: nil))
      return
    }
    pendingPickResult = result
    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item, .data], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(documentTypes: ["public.data", "public.item"], in: .import)
    }
    picker.delegate = self
    picker.allowsMultipleSelection = false
    vc.present(picker, animated: true)
  }

  private func presentFileExporter(name: String, data: Data, result: @escaping FlutterResult) {
    do {
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
      let fileUrl = docs.appendingPathComponent(name)
      try data.write(to: fileUrl, options: .atomic)
      guard let vc = activeViewController() else {
        result(["saved": true, "path": fileUrl.path])
        return
      }
      pendingSaveResult = result
      pendingSavePath = fileUrl.path
      let picker: UIDocumentPickerViewController
      if #available(iOS 14.0, *) {
        picker = UIDocumentPickerViewController(forExporting: [fileUrl], asCopy: true)
      } else {
        picker = UIDocumentPickerViewController(url: fileUrl, in: .exportToService)
      }
      picker.delegate = self
      vc.present(picker, animated: true)
    } catch {
      result(FlutterError(code: "SAVE_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    if let pickCb = pendingPickResult {
      pendingPickResult = nil
      guard let url = urls.first else {
        pickCb(nil)
        return
      }
      let scoped = url.startAccessingSecurityScopedResource()
      defer {
        if scoped { url.stopAccessingSecurityScopedResource() }
      }
      do {
        let data = try Data(contentsOf: url)
        pickCb([
          "name": url.lastPathComponent,
          "bytes": FlutterStandardTypedData(bytes: data),
          "size": data.count,
        ])
      } catch {
        pickCb(FlutterError(code: "READ_FAILED", message: error.localizedDescription, details: nil))
      }
    } else if let saveCb = pendingSaveResult {
      let path = urls.first?.path ?? pendingSavePath ?? ""
      pendingSaveResult = nil
      pendingSavePath = nil
      saveCb(["saved": true, "path": path])
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    if let pickCb = pendingPickResult {
      pendingPickResult = nil
      pickCb(nil)
    } else if let saveCb = pendingSaveResult {
      let fallback = pendingSavePath
      pendingSaveResult = nil
      pendingSavePath = nil
      // File was already saved into app's Files-accessible Documents folder!
      saveCb(["saved": fallback != nil, "path": fallback ?? ""])
    }
  }
}
