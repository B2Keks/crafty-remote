import XCTest
@testable import CraftyRemote

final class CraftyProtocolTests: XCTestCase {

    // MARK: UUIDs

    func testUUIDFormat() {
        XCTAssertEqual(CraftyProtocol.uuidString(0x11), "00000011-4C45-4B43-4942-265A524F5453")
        XCTAssertEqual(CraftyProtocol.uuidString(0x1B3), "000001B3-4C45-4B43-4942-265A524F5453")
        XCTAssertEqual(CraftyCharacteristic(uuidString: "000001c3-4c45-4b43-4942-265a524f5453"), .projectStatus2)
        XCTAssertNil(CraftyCharacteristic(uuidString: "00000099-4C45-4B43-4942-265A524F5453"))
    }

    func testOnlyDocumentedCharacteristicsAreWritable() {
        let writable = Set(CraftyCharacteristic.allCases.filter(\.isWritable))
        XCTAssertEqual(writable, [.targetTemperature, .boostOffset, .ledBrightness, .autoOffTime,
                                  .heaterOn, .heaterOff, .securityCode, .projectStatus2])
        XCTAssertFalse(CraftyCharacteristic.projectStatus1.isWritable)
    }

    // MARK: Primitives

    func testUInt16LittleEndian() {
        XCTAssertEqual(CraftyProtocol.encodeUInt16(1850), Data([0x3A, 0x07]))
        XCTAssertEqual(CraftyProtocol.decodeUInt16(Data([0x3A, 0x07])), 1850)
        XCTAssertNil(CraftyProtocol.decodeUInt16(Data([0x3A])))
        XCTAssertEqual(CraftyProtocol.decodeUInt16(Data([0, 0, 0x34, 0x12]), offset: 2), 0x1234)
    }

    func testTemperature() {
        XCTAssertEqual(CraftyProtocol.encodeTemperature(185), Data([0x3A, 0x07]))
        XCTAssertEqual(CraftyProtocol.decodeTemperature(Data([0x3A, 0x07])), 185.0)
        XCTAssertEqual(CraftyProtocol.decodeTemperature(Data([0x3B, 0x07])), 185.1)
    }

    func testBattery() {
        XCTAssertEqual(CraftyProtocol.decodeBattery(Data([87])), 87)
        XCTAssertEqual(CraftyProtocol.decodeBattery(Data([87, 0])), 87)
        XCTAssertNil(CraftyProtocol.decodeBattery(Data()))
    }

    func testString() {
        XCTAssertEqual(CraftyProtocol.decodeString(Data("V1.23\0\0".utf8)), "V1.23")
        XCTAssertNil(CraftyProtocol.decodeString(Data([0, 0])))
    }

    // MARK: Clamping

    func testClampTarget() {
        XCTAssertEqual(CraftyProtocol.clampTarget(10), 40)
        XCTAssertEqual(CraftyProtocol.clampTarget(180), 180)
        XCTAssertEqual(CraftyProtocol.clampTarget(250), 210)
    }

    func testClampBoost() {
        XCTAssertEqual(CraftyProtocol.clampBoost(0, target: 180), 1)
        XCTAssertEqual(CraftyProtocol.clampBoost(15, target: 180), 15)
        XCTAssertEqual(CraftyProtocol.clampBoost(150, target: 40), 99)
        XCTAssertEqual(CraftyProtocol.clampBoost(50, target: 200), 10)
        XCTAssertEqual(CraftyProtocol.clampBoost(5, target: 209), 1)
        XCTAssertNil(CraftyProtocol.clampBoost(5, target: 210))
    }

    func testClampLEDAndAutoOff() {
        XCTAssertEqual(CraftyProtocol.clampLED(-5), 0)
        XCTAssertEqual(CraftyProtocol.clampLED(150), 100)
        XCTAssertEqual(CraftyProtocol.clampAutoOff(0), 30)
        XCTAssertEqual(CraftyProtocol.clampAutoOff(120), 120)
        XCTAssertEqual(CraftyProtocol.clampAutoOff(99_999), 600)
    }

    // MARK: Registers

    func testStatusRegisterLong() {
        var data = Data("CY123456".utf8)
        data.append(contentsOf: [0x0C, 0x00])
        let reg = StatusRegister(data: data)
        XCTAssertEqual(reg?.serialNumber, "CY123456")
        XCTAssertEqual(reg?.raw, 0x000C)
        XCTAssertEqual(reg?.vibrationOnReady, true)
        XCTAssertEqual(reg?.fahrenheit, true)
    }

    func testStatusRegisterShort() {
        let reg = StatusRegister(data: Data([0x04, 0x00]))
        XCTAssertNil(reg?.serialNumber)
        XCTAssertEqual(reg?.vibrationOnReady, true)
        XCTAssertEqual(reg?.fahrenheit, false)
        XCTAssertNil(StatusRegister(data: Data([0x04])))
    }

    func testProjectStatus1() {
        let s = ProjectStatus1(raw: 0x0110)
        XCTAssertTrue(s.isHeating)
        XCTAssertTrue(s.isReady)
        XCTAssertFalse(s.isBoost)
        XCTAssertFalse(s.hasError)
        XCTAssertEqual(OperatingMode(s), .normal)
        XCTAssertEqual(OperatingMode(ProjectStatus1(raw: 0x0030)), .boost)
        XCTAssertEqual(OperatingMode(ProjectStatus1(raw: 0x0070)), .superboost)
        XCTAssertEqual(ProjectStatus1(raw: 0x2010).errorBits, 0x2000)
        XCTAssertTrue(ProjectStatus1(raw: 0x0008).hasError)
    }

    func testProjectStatus2InvertedBits() {
        let s = ProjectStatus2(raw: 0x0000)
        XCTAssertTrue(s.vibrationEnabled)
        XCTAssertTrue(s.chargeLEDEnabled)
        XCTAssertTrue(s.permanentBluetooth)
        XCTAssertFalse(s.findDeviceActive)
        let t = ProjectStatus2(raw: 0x100B)
        XCTAssertFalse(t.vibrationEnabled)
        XCTAssertFalse(t.chargeLEDEnabled)
        XCTAssertFalse(t.permanentBluetooth)
        XCTAssertTrue(t.findDeviceActive)
    }

    func testReadModifyWriteChangesOnlyOneBit() {
        let s = ProjectStatus2(raw: 0xA5A4)
        XCTAssertEqual(s.settingVibration(false), 0xA5A5)
        XCTAssertEqual(ProjectStatus2(raw: 0xA5A5).settingVibration(true), 0xA5A4)
        XCTAssertEqual(s.settingChargeLED(false), 0xA5A6)
        XCTAssertEqual(s.settingFindDevice(), 0xA5AC)
        XCTAssertEqual(s.settingPermanentBluetooth(false), 0xB5A4)
        XCTAssertEqual(ProjectStatus2(raw: 0xB5A4).settingPermanentBluetooth(true), 0xA5A4)
        XCTAssertEqual(CraftyProtocol.setBits(0xFFFF, mask: 0x0100, on: false), 0xFEFF)
    }

    func testChargeState() {
        var c = ChargeState(powerStatus: 0x0001, batteryStatus1: 0x0050, batteryStatus2: 0)
        XCTAssertTrue(c.chargerConnected)
        XCTAssertTrue(c.batteryFull)
        XCTAssertFalse(c.isCharging)
        c.batteryStatus1 = 0x0010
        XCTAssertFalse(c.batteryFull)
        XCTAssertTrue(c.isCharging)
        c = ChargeState(powerStatus: 0, batteryStatus1: 0x0050, batteryStatus2: 0x8000)
        XCTAssertFalse(c.chargerConnected)
        XCTAssertFalse(c.batteryFull)
        XCTAssertTrue(c.chargeError)
        XCTAssertTrue(ChargeState(powerStatus: 0, batteryStatus1: 0, batteryStatus2: 0x2000).chargerConnected)
    }

    // MARK: Commands

    func testHeaterCommands() {
        XCTAssertEqual(CraftyCommand.heaterOn.writes, [CraftyWrite(characteristic: .heaterOn, data: Data([0, 0]))])
        XCTAssertEqual(CraftyCommand.heaterOff.writes, [CraftyWrite(characteristic: .heaterOff, data: Data([0, 0]))])
    }

    func testSetTargetRewritesBoost() {
        let w = CraftyCommand.setTarget(185, currentBoost: 10).writes
        XCTAssertEqual(w, [
            CraftyWrite(characteristic: .targetTemperature, data: Data([0x3A, 0x07])),
            CraftyWrite(characteristic: .boostOffset, data: Data([0x64, 0x00])),
        ])
    }

    func testSetTargetClampsAndReducesBoost() {
        let w = CraftyCommand.setTarget(205, currentBoost: 15).writes
        XCTAssertEqual(w[0].data, CraftyProtocol.encodeTemperature(205))
        XCTAssertEqual(w[1].data, CraftyProtocol.encodeTemperature(5))
        let high = CraftyCommand.setTarget(300, currentBoost: 15).writes
        XCTAssertEqual(high, [CraftyWrite(characteristic: .targetTemperature, data: CraftyProtocol.encodeTemperature(210))])
        let low = CraftyCommand.setTarget(0, currentBoost: nil).writes
        XCTAssertEqual(low, [CraftyWrite(characteristic: .targetTemperature, data: CraftyProtocol.encodeTemperature(40))])
    }

    func testSetBoost() {
        XCTAssertEqual(CraftyCommand.setBoost(20, currentTarget: 180).writes,
                       [CraftyWrite(characteristic: .boostOffset, data: CraftyProtocol.encodeTemperature(20))])
        XCTAssertEqual(CraftyCommand.setBoost(50, currentTarget: 190).writes.first?.data,
                       CraftyProtocol.encodeTemperature(20))
        XCTAssertEqual(CraftyCommand.setBoost(5, currentTarget: 210).writes, [])
    }

    func testSetLEDAndAutoOff() {
        XCTAssertEqual(CraftyCommand.setLED(150).writes,
                       [CraftyWrite(characteristic: .ledBrightness, data: Data([100, 0]))])
        XCTAssertEqual(CraftyCommand.setAutoOff(seconds: 120).writes, [
            CraftyWrite(characteristic: .securityCode, data: Data([0x2F, 0x03])),
            CraftyWrite(characteristic: .autoOffTime, data: Data([120, 0])),
        ])
        XCTAssertEqual(CraftyCommand.setAutoOff(seconds: 0).writes.last?.data, Data([30, 0]))
    }

    func testAllCommandWritesTargetWritableCharacteristics() {
        let commands: [CraftyCommand] = [
            .heaterOn, .heaterOff, .setTarget(180, currentBoost: 10), .setBoost(10, currentTarget: 180),
            .setLED(50), .setAutoOff(seconds: 90), .writeProjectStatus2(0x0008),
        ]
        for w in commands.flatMap(\.writes) {
            XCTAssertTrue(w.characteristic.isWritable, "\(w.characteristic)")
        }
    }
}
