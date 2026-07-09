//
//  HistoricalEraCatalog.swift
//  BibleMap3D
//
//  Default historical era tile configurations for the biblical timeline.
//

import Foundation

enum HistoricalEraCatalog {
    /// Era breakpoints aligned to major periods in the biblical dataset.
    /// Replace URL templates with your CDN or bundled tile paths.
    static let bibleMapEras: [HistoricalEraConfiguration] = [
        HistoricalEraConfiguration(
            id: "patriarchal",
            year: -2500,
            tileURLTemplate: "https://tiles.biblemap3d.example/patriarchal/{z}/{x}/{y}.png"
        ),
        HistoricalEraConfiguration(
            id: "exodus",
            year: -1400,
            tileURLTemplate: "https://tiles.biblemap3d.example/exodus/{z}/{x}/{y}.png"
        ),
        HistoricalEraConfiguration(
            id: "monarchy",
            year: -1000,
            tileURLTemplate: "https://tiles.biblemap3d.example/monarchy/{z}/{x}/{y}.png"
        ),
        HistoricalEraConfiguration(
            id: "exile",
            year: -600,
            tileURLTemplate: "https://tiles.biblemap3d.example/exile/{z}/{x}/{y}.png"
        ),
        HistoricalEraConfiguration(
            id: "second-temple",
            year: -400,
            tileURLTemplate: "https://tiles.biblemap3d.example/second_temple/{z}/{x}/{y}.png"
        ),
        HistoricalEraConfiguration(
            id: "roman",
            year: 0,
            tileURLTemplate: "https://tiles.biblemap3d.example/roman/{z}/{x}/{y}.png"
        )
    ]
}
