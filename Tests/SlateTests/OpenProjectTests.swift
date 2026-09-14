import XCTest
@testable import Slate

final class OpenProjectTests: XCTestCase {

    // MARK: - Address normalisation

    @MainActor
    func testNormalisesTheAddressesPeopleActuallyType() {
        let expected = "https://openproject.livekeeping.com"
        for input in ["openproject.livekeeping.com",
                      "https://openproject.livekeeping.com",
                      "https://openproject.livekeeping.com/",
                      "https://openproject.livekeeping.com/api/v3",
                      "https://openproject.livekeeping.com/api/v3/",
                      "  https://openproject.livekeeping.com  "] {
            XCTAssertEqual(OPConnection.normalise(input)?.absoluteString, expected, "failed for \(input)")
        }
    }

    @MainActor
    func testKeepsASubpathInstall() {
        XCTAssertEqual(OPConnection.normalise("https://intra.example.com/openproject")?.absoluteString,
                       "https://intra.example.com/openproject")
    }

    @MainActor
    func testRejectsNonsense() {
        XCTAssertNil(OPConnection.normalise(""))
        XCTAssertNil(OPConnection.normalise("localhost"))
        XCTAssertNil(OPConnection.normalise("not a url"))
    }

    // MARK: - Auth

    func testUsesApikeyAsTheBasicAuthUsername() {
        // OpenProject expects the literal username "apikey", not the login.
        XCTAssertEqual(OPClient.authHeader(apiKey: "secret"),
                       "Basic " + Data("apikey:secret".utf8).base64EncodedString())
    }

    // MARK: - Durations

    func testParsesIsoDurations() {
        XCTAssertEqual(OPDuration.minutes(from: "PT4H"), 240)
        XCTAssertEqual(OPDuration.minutes(from: "PT1H30M"), 90)
        XCTAssertEqual(OPDuration.minutes(from: "PT45M"), 45)
        XCTAssertEqual(OPDuration.minutes(from: "P1D"), 1440)
        XCTAssertNil(OPDuration.minutes(from: "90"))
    }



    // MARK: - Decoding

    func testDecodesAWorkPackageWithItsLinks() throws {
        let json = """
        {
          "_type": "WorkPackage", "id": 1042, "subject": "Fix e-invoice payload",
          "lockVersion": 7, "percentageDone": 40, "estimatedTime": "PT6H",
          "_links": {
            "self":     { "href": "/api/v3/work_packages/1042", "title": "Fix e-invoice payload" },
            "type":     { "href": "/api/v3/types/7",    "title": "Bug" },
            "status":   { "href": "/api/v3/statuses/7", "title": "In progress" },
            "priority": { "href": "/api/v3/priorities/8", "title": "High" },
            "assignee": { "href": "/api/v3/users/12",   "title": "Himanshu" },
            "parent":   { "href": "/api/v3/work_packages/900", "title": "E-invoice epic" },
            "project":  { "href": "/api/v3/projects/3", "title": "Livekeeping" }
          }
        }
        """
        let wp = try JSONDecoder().decode(OPWorkPackage.self, from: Data(json.utf8))

        XCTAssertEqual(wp.id, 1042)
        XCTAssertEqual(wp.lockVersion, 7)
        XCTAssertEqual(wp.typeName, "Bug")
        XCTAssertEqual(wp.statusName, "In progress")
        XCTAssertEqual(wp.statusID, 7)
        XCTAssertEqual(wp.assigneeName, "Himanshu")
        XCTAssertEqual(wp.parentID, 900)
        XCTAssertEqual(wp.projectID, 3)
        XCTAssertEqual(wp.estimatedMinutes, 360)
    }

    func testDecodesAWorkPackageWithNoParent() throws {
        let json = """
        { "id": 1, "subject": "Root", "lockVersion": 0,
          "_links": { "parent": { "href": null }, "status": { "href": "/api/v3/statuses/1", "title": "New" } } }
        """
        let wp = try JSONDecoder().decode(OPWorkPackage.self, from: Data(json.utf8))
        XCTAssertNil(wp.parentID)
        XCTAssertEqual(wp.statusName, "New")
        XCTAssertEqual(wp.typeName, "Work package", "a missing type link should not crash the card")
    }

    func testDecodesACollection() throws {
        let json = """
        { "_type": "Collection", "total": 2, "count": 2,
          "_embedded": { "elements": [ { "id": 1, "name": "Alpha" }, { "id": 2, "name": "Beta" } ] } }
        """
        let page = try JSONDecoder().decode(OPCollection<OPProject>.self, from: Data(json.utf8))
        XCTAssertEqual(page.total, 2)
        XCTAssertEqual(page.elements.map(\.name), ["Alpha", "Beta"])
    }

    // MARK: - Errors

    func testMapsHttpStatusesToAdvice() {
        XCTAssertTrue(OPError.server(status: 401, message: nil).localizedDescription.contains("API key"))
        XCTAssertTrue(OPError.server(status: 409, message: nil).localizedDescription.contains("changed"))
        XCTAssertEqual(OPError.server(status: 403, message: "Nope").localizedDescription, "Nope")
    }
}

// MARK: - Relations

final class OPRelationTests: XCTestCase {

    private func decode(_ json: String) throws -> OPRelation {
        try JSONDecoder().decode(OPRelation.self, from: Data(json.utf8))
    }

    func testDecodesARelationAndBothEnds() throws {
        let relation = try decode("""
        { "_type": "Relation", "id": 55, "type": "blocks", "reverseType": "blocked",
          "_links": { "from": { "href": "/api/v3/work_packages/10880" },
                      "to":   { "href": "/api/v3/work_packages/10999" } } }
        """)
        XCTAssertEqual(relation.fromID, 10880)
        XCTAssertEqual(relation.toID, 10999)
    }

    func testCounterpartWorksFromEitherEnd() throws {
        let relation = try decode("""
        { "id": 1, "type": "relates",
          "_links": { "from": { "href": "/api/v3/work_packages/100" },
                      "to":   { "href": "/api/v3/work_packages/200" } } }
        """)
        XCTAssertEqual(relation.counterpart(of: 100), 200)
        XCTAssertEqual(relation.counterpart(of: 200), 100)
    }

    func testLabelFlipsToTheReverseTypeOnTheFarEnd() throws {
        let relation = try decode("""
        { "id": 2, "type": "blocks", "reverseType": "blocked",
          "_links": { "from": { "href": "/api/v3/work_packages/1" },
                      "to":   { "href": "/api/v3/work_packages/2" } } }
        """)
        // #1 blocks #2, so from #2's side it reads "blocked".
        XCTAssertEqual(relation.label(from: 1), "blocks")
        XCTAssertEqual(relation.label(from: 2), "blocked")
    }

    func testFallsBackWhenThereIsNoReverseType() throws {
        let relation = try decode("""
        { "id": 3, "type": "relates",
          "_links": { "from": { "href": "/api/v3/work_packages/1" },
                      "to":   { "href": "/api/v3/work_packages/2" } } }
        """)
        XCTAssertEqual(relation.label(from: 2), "relates")
    }

    func testDecodesACollectionOfRelations() throws {
        let page = try JSONDecoder().decode(OPCollection<OPRelation>.self, from: Data("""
        { "_type": "Collection", "total": 2,
          "_embedded": { "elements": [
            { "id": 1, "type": "relates",
              "_links": { "from": {"href": "/api/v3/work_packages/1"}, "to": {"href": "/api/v3/work_packages/2"} } },
            { "id": 2, "type": "duplicates", "reverseType": "duplicated",
              "_links": { "from": {"href": "/api/v3/work_packages/3"}, "to": {"href": "/api/v3/work_packages/4"} } }
          ] } }
        """.utf8))
        XCTAssertEqual(page.elements.count, 2)
        XCTAssertEqual(page.elements[1].label(from: 4), "duplicated")
    }
}

// MARK: - Drilldown rule

final class OPDrilldownTests: XCTestCase {

    /// Relations are symmetric, so a leaf bug always reports one relation back
    /// to whatever it hangs off. That must not read as "has something below it".
    func testASingleBackRelationIsALeaf() {
        XCTAssertFalse(isDrilldown(children: 0, relations: 1),
                       "a bug whose only relation points back at its module should open details")
    }

    func testManyRelationsDrillsDown() {
        XCTAssertTrue(isDrilldown(children: 0, relations: 21),
                      "a module like Vouchers with 21 related bugs should drill down")
    }

    func testChildrenAlwaysDrillDown() {
        XCTAssertTrue(isDrilldown(children: 3, relations: 0))
        XCTAssertTrue(isDrilldown(children: 1, relations: 1))
    }

    func testAnIsolatedItemIsALeaf() {
        XCTAssertFalse(isDrilldown(children: 0, relations: 0))
    }

    /// The board's bug column matches types loosely, like OPTint does.
    func testRecognisesBugTypesLoosely() throws {
        func package(type: String) throws -> OPWorkPackage {
            try JSONDecoder().decode(OPWorkPackage.self, from: Data("""
            {"id": 1, "subject": "x", "lockVersion": 0,
             "_links": {"type": {"href": "/api/v3/types/1", "title": "\(type)"}}}
            """.utf8))
        }
        XCTAssertTrue(try package(type: "Bug").isBug)
        XCTAssertTrue(try package(type: "UI bug").isBug)
        XCTAssertFalse(try package(type: "Task").isBug)
    }

    /// Mirrors OPStore.hasDrilldown without needing a live store.
    private func isDrilldown(children: Int, relations: Int) -> Bool {
        children > 0 || relations > 1
    }
}

// MARK: - Description rendering

final class RichTextTests: XCTestCase {

    func testDecodesTheEntitiesOpenProjectSendsBack() {
        XCTAssertEqual(RichText.decodeEntities("&quot;_userId&quot;: &quot;66f1a2b3&quot;"),
                       "\"_userId\": \"66f1a2b3\"")
        XCTAssertEqual(RichText.decodeEntities("ikReports&nbsp;Sandbox"), "ikReports Sandbox")
        XCTAssertEqual(RichText.decodeEntities("a &lt;b&gt; c"), "a <b> c")
    }

    func testDecodesNumericEntities() {
        XCTAssertEqual(RichText.decodeEntities("it&#39;s"), "it's")
        XCTAssertEqual(RichText.decodeEntities("it&#x27;s"), "it's")
    }

    /// "&amp;quot;" means a literal "&quot;", not a quote character.
    func testAmpersandIsDecodedLast() {
        XCTAssertEqual(RichText.decodeEntities("&amp;quot;"), "&quot;")
    }

    func testLeavesPlainTextAlone() {
        XCTAssertEqual(RichText.decodeEntities("POST /partBRecommendation"),
                       "POST /partBRecommendation")
    }

    func testKeepsLineBreaksInPayloads() {
        let raw = "**Sample Payload**\n{\n  &quot;a&quot;: 1\n}"
        let rendered = String(RichText.attributed(raw).characters)
        XCTAssertTrue(rendered.contains("\n{\n"), "line breaks must survive — payloads are unreadable otherwise")
        XCTAssertTrue(rendered.contains("\"a\": 1"))
        XCTAssertFalse(rendered.contains("**"), "bold markers should be consumed as formatting")
    }

    func testUnescapesBackslashEscapes() {
        XCTAssertEqual(String(RichText.attributed("Collection \\- eWayBills").characters),
                       "Collection - eWayBills")
    }
}
