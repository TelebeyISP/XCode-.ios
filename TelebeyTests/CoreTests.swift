import XCTest
@testable import Telebey

final class CoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func line(_ status: Line.Status = .active, used: Double = 0, limit: Double? = 5_120, days: Double? = 10) -> Line {
        Line(id: "1", iccid: "8997101234567890001", msisdn: "971500000001", status: status, dataUsedMb: used, planId: "p", planName: "Starter Plan",
             planDataLimitMb: limit, apn: "internet", simType: "esim", activationCode: "LPA:1$smdp.example.com$ABC-1", expiresAt: days.map { now.addingTimeInterval($0 * 86_400) })
    }

    func testReadsLinesFromTheServer() throws {
        let json = """
        {"id":"s1","userId":null,"userEmail":"a@b.c","userName":"","iccid":"89","imsi":"","msisdn":"","status":"something-new","dataUsedMb":0,"planId":null,"planName":null,
         "planDataLimitMb":-1,"apn":"internet","simType":"physical","activationCode":"","orderId":null,"activatedAt":null,"expiresAt":"2026-12-22T14:49:35.652Z","createdAt":"x","updatedAt":"x"}
        """
        let line = try API.decoder.decode(Line.self, from: Data(json.utf8))
        XCTAssertEqual(line.status, .other)
        XCTAssertNil(line.limitMb)
        XCTAssertEqual(try XCTUnwrap(line.expiresAt).timeIntervalSince1970, 1_797_950_975.652, accuracy: 0.01)
    }

    func testPaymentOnItsWay() throws {
        let json = """
        {"id":"TB-1","items":[],"totalCents":500,"status":"processing","shipping":null,"tracking":"","createdAt":"2026-12-22T14:49:35.652Z","paying":%@}
        """
        func order(_ paying: String) throws -> Order { try API.decoder.decode(Order.self, from: Data(json.replacingOccurrences(of: "%@", with: paying).utf8)) }
        XCTAssertEqual(try order("true").statusText, "Checking your payment")
        XCTAssertEqual(try order("null").statusText, "Waiting for payment")
    }

    func testDataLeft() {
        XCTAssertEqual(line(used: 1_024).leftMb, 4_096)
        XCTAssertEqual(line(used: 9_999).leftMb, 0)
        XCTAssertEqual(line(used: 9_999).usedShare, 1)
        XCTAssertNil(line(limit: -1).leftMb)
    }

    func testDaysLeft() {
        XCTAssertEqual(line(days: 0.5).daysLeft(at: now), 0)
        XCTAssertEqual(line(days: 3.2).daysLeft(at: now), 3)
        XCTAssertNil(line(days: -1).daysLeft(at: now))
        XCTAssertTrue(line(days: -1).hasEnded(at: now))
        XCTAssertFalse(line(days: nil).hasEnded(at: now))
    }

    func testHealthFollowsTheLine() {
        XCTAssertEqual(line(.assigned).health(at: now), .ready)
        XCTAssertEqual(line(used: 100).health(at: now), .good)
        XCTAssertEqual(line(used: 3_000).health(at: now), .good)
        XCTAssertEqual(line(used: 4_900).health(at: now), .low)
        XCTAssertEqual(line(used: 5_120).health(at: now), .empty)
        XCTAssertEqual(line(days: 1).health(at: now), .endsSoon)
        XCTAssertEqual(line(days: -1).health(at: now), .ended)
        XCTAssertEqual(line(used: 90_000, limit: -1).health(at: now), .good)
    }

    func testReminderIsTwoDaysBeforeTheEnd() {
        XCTAssertEqual(Reminders.moment(for: line(days: 10), now: now), now.addingTimeInterval(8 * 86_400))
        XCTAssertNil(Reminders.moment(for: line(days: 1), now: now))
        XCTAssertNil(Reminders.moment(for: line(.assigned, days: 10), now: now))
    }

    func testEsimLinkKeepsTheWholeCode() throws {
        let url = try XCTUnwrap(line().esimInstallURL)
        let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
        XCTAssertEqual(code, "LPA:1$smdp.example.com$ABC-1")
    }

    func testNumbers() {
        XCTAssertEqual(Format.gigabytes(0), "0")
        XCTAssertEqual(Format.gigabytes(1_536), "1.5")
        XCTAssertEqual(Format.gigabytes(5_120), "5")
        XCTAssertEqual(Format.gigabytes(10_200), "10")
        XCTAssertEqual(Format.gigabytes(13_620), "13")
        XCTAssertEqual(Format.money(1_500), "$15")
        XCTAssertEqual(Format.money(1_505), "$15.05")
    }

    func testAddressNeedsEverythingButThePostcode() {
        var address = Address(name: "A", phone: "1", address: "B", city: "C", postcode: "", country: "D")
        XCTAssertTrue(address.isComplete)
        address.city = "  "
        XCTAssertFalse(address.isComplete)
    }

    func testTextTheServerFillsIn() {
        XCTAssertEqual(LServer("Renew Starter Plan"), "Renew Starter Plan")
        XCTAssertEqual(LServer("30 days for SIM ending 0001"), "30 days for SIM ending 0001")
        XCTAssertEqual(LServer("Adds 5GB to SIM ending 0001"), "Adds 5GB to SIM ending 0001")
        XCTAssertEqual(LServer("Something else"), "Something else")
        XCTAssertEqual(L("for {n} days", ["n": "1"]), "for 1 day")
        XCTAssertEqual(L("for {n} days", ["n": "30"]), "for 30 days")
        XCTAssertEqual(L("لمدة {n} يومًا", ["n": "7"]), "لمدة 7 أيام")
        XCTAssertEqual(L("لمدة {n} يومًا", ["n": "30"]), "لمدة 30 يومًا")
    }

    func testProducts() {
        var product = Product(id: "1", name: "A", description: "", priceCents: 1, category: "Routers", stock: 0, image: "/products/a.svg")
        XCTAssertTrue(product.isSoldOut)
        product.stock = 3
        XCTAssertEqual(product.most, 3)
        product.category = "Plans"
        product.stock = 0
        XCTAssertFalse(product.isSoldOut)
        let site = URL(string: "https://example.com")!
        XCTAssertEqual(product.picture(on: site)?.absoluteString, "https://example.com/products/a.png")
        product.image = "https://cdn.example.com/b.webp"
        XCTAssertEqual(product.picture(on: site)?.absoluteString, "https://cdn.example.com/b.webp")
    }

    func testDailyData() throws {
        XCTAssertEqual(try XCTUnwrap(line(used: 1_024, days: 8.5).dailyMb(at: now)), 512)
        XCTAssertNil(line(limit: -1).dailyMb(at: now))
        XCTAssertNil(line(used: 5_120).dailyMb(at: now))
        XCTAssertNil(line(days: 0.5).dailyMb(at: now))
    }

    func testNoticesALineThatStartsWorking() {
        let on = line()
        var before = on
        for status in [Line.Status.assigned, .pending] {
            before.status = status
            XCTAssertEqual(Store.lineSwitchedOn(from: [before], to: [on]), on)
        }
        // Not when it already worked, was unblocked, is new here or still isn't on.
        XCTAssertNil(Store.lineSwitchedOn(from: [on], to: [on]))
        XCTAssertNil(Store.lineSwitchedOn(from: [], to: [on]))
        XCTAssertNil(Store.lineSwitchedOn(from: [before], to: [before]))
        before.status = .blocked
        XCTAssertNil(Store.lineSwitchedOn(from: [before], to: [on]))
    }

    func testLineNames() {
        var line = line()
        XCTAssertEqual(line.title, "+971500000001")
        line.nickname = "Mum"
        XCTAssertEqual(line.title, "Mum")
    }

    func testShopLinks() throws {
        let shop = Shop(id: "1", name: "Telebey Marina", address: "Tower 1, Dubai", phone: "+971 4 000 0000", hours: "9 to 5")
        XCTAssertEqual(shop.call?.absoluteString, "tel:+97140000000")
        let map = URLComponents(url: try XCTUnwrap(shop.map), resolvingAgainstBaseURL: false)
        XCTAssertEqual(map?.queryItems?.first?.value, "Telebey Marina, Tower 1, Dubai")
    }

    func testUsageByPeriod() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // 15 January 2027.
        let items = [
            UsageDay(simId: "1", day: "2027-01-15", country: "Oman", usedMb: 100), UsageDay(simId: "2", day: "2027-01-15", country: "", usedMb: 50),
            UsageDay(simId: "1", day: "2027-01-01", country: "Oman", usedMb: 25), UsageDay(simId: "1", day: "2026-12-31", country: "UAE", usedMb: 10),
            UsageDay(simId: "1", day: "2024-01-01", country: "UAE", usedMb: 999), UsageDay(simId: "1", day: "odd", country: "", usedMb: 999),
        ]
        let days = UsagePeriod.day.bars(items, now: now, calendar: calendar)
        XCTAssertEqual(days.count, 30)
        XCTAssertEqual(days.last?.usedMb, 150)
        XCTAssertEqual(days.reduce(0) { $0 + $1.usedMb }, 185)
        let months = UsagePeriod.month.bars(items, now: now, calendar: calendar)
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.suffix(2).map(\.usedMb), [10, 175])
        XCTAssertEqual(UsagePeriod.week.bars(items, now: now, calendar: calendar).reduce(0) { $0 + $1.usedMb }, 185)
    }

    func testNotices() throws {
        let json = """
        {"id":"n1","kind":"expiring","title":"Your plan ends soon","text":"{line} runs until {date}. Renew it to stay online.",
         "values":{"line":"Mum","date":"2026-12-22T14:49:35.652Z"},"simId":"s1","createdAt":"2026-12-20T14:49:35.652Z","read":false}
        """
        var notice = try API.decoder.decode(Notice.self, from: Data(json.utf8))
        XCTAssertFalse(notice.shownText.contains("{"))
        XCTAssertFalse(notice.shownText.contains("T14:49"))
        XCTAssertTrue(notice.shownText.contains("Mum"))
        // The phone reminds of endings by itself, so only the others become a notification.
        XCTAssertTrue(Reminders.news(in: [notice], since: .distantPast).isEmpty)
        notice.kind = "usage90"
        XCTAssertEqual(Reminders.news(in: [notice], since: .distantPast).count, 1)
        XCTAssertTrue(Reminders.news(in: [notice], since: notice.createdAt).isEmpty)
        notice.kind = "message"
        notice.text = "Use {line} today"
        XCTAssertEqual(notice.shownText, "Use {line} today")
    }

    func testEsimPartsAndRemoving() {
        XCTAssertEqual(line().esimParts?.address, "smdp.example.com")
        XCTAssertEqual(line().esimParts?.code, "ABC-1")
        XCTAssertFalse(line().canBeRemoved(at: now))
        XCTAssertTrue(line(days: -1).canBeRemoved(at: now))
        XCTAssertTrue(line(.blocked).canBeRemoved(at: now))
        XCTAssertFalse(line(.assigned).canBeRemoved(at: now))
    }

    func testTopUpsAndPlanCountries() {
        var plan = Plan(id: "t", name: "Extra", description: "", dataLabel: "5GB", priceCents: 900, validityDays: 0, features: [], popular: false, dataLimitMb: 5_120)
        XCTAssertEqual(line().topUps(from: [plan], at: now), [plan])
        XCTAssertTrue(line(limit: -1).topUps(from: [plan], at: now).isEmpty)
        XCTAssertTrue(line(days: -1).topUps(from: [plan], at: now).isEmpty)
        plan.countries = ["Oman", "Saudi Arabia"]
        XCTAssertTrue(plan.works(in: "saudi"))
        XCTAssertTrue(plan.works(in: " "))
        XCTAssertFalse(plan.works(in: "Japan"))
    }

    func testNeedsRenewal() {
        XCTAssertFalse(line(used: 1_024, days: 10).needsRenewal(at: now))
        XCTAssertTrue(line(used: 1_024, days: 2.9).needsRenewal(at: now))
        XCTAssertTrue(line(days: -1).needsRenewal(at: now))
        XCTAssertTrue(line(used: 4_700).needsRenewal(at: now))
        XCTAssertFalse(line(used: 99_999, limit: -1).needsRenewal(at: now))
        XCTAssertFalse(line(.blocked, days: -1).needsRenewal(at: now))
    }
}
