#if QA
import AppKit
import SwiftUI
import Foundation
import CryptoKit

@MainActor enum Tests {
    private static let fm = FileManager.default
    private static func expect(_ ok: Bool, _ reason: String) throws {
        if !ok { throw SaveProblem("Check failed: " + reason) }
    }
    private static func rejected(_ action: () throws -> Void) throws {
        do { try action() } catch { return }
        throw SaveProblem("Unsafe operation unexpectedly succeeded")
    }
    private static func snapshot(_ model: Selection, width: Int, at file: URL) throws {
        let rect = NSRect(x:0, y:0, width:width, height:width > 810 ? 640 : 600)
        let win = NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        win.appearance=NSAppearance(named:.darkAqua)
        let view=NSHostingView(rootView:LibraryView(model:model))
        view.sizingOptions=[]
        win.contentView=view
        view.frame=rect
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard !win.isVisible, let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw SaveProblem("Offscreen error") }
        view.cacheDisplay(in:view.bounds,to:rep)
        guard let png=rep.representation(using:.png,properties:[:]), png.count>8000 else { throw SaveProblem("Preview failed") }
        try png.write(to:file,options:.withoutOverwriting)
        print("Preview: \(rep.pixelsWide)x\(rep.pixelsHigh) at \(file.lastPathComponent)")
    }
    // Construct non-playable buffers from public descriptions, never user saves.
    private static func fixture(catalog: URL, library: URL, provider: URL) throws {
        let bytes = try Data(contentsOf: catalog)
        guard var rows = try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]] else {
            throw SaveProblem("Invalid test catalogue")
        }
        func hash(_ d: Data) -> String {
            SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
        }
        func le(_ n: Int) -> Data {
            var word = UInt32(n).littleEndian
            return withUnsafeBytes(of: &word) { Data($0) }
        }
        for i in rows.indices {
            guard let name = rows[i]["name"] as? String, let label = name.data(using: .utf16LittleEndian),
                  label.count < 260, let time = rows[i]["saved"] as? Int else {
                throw SaveProblem("Invalid test metadata")
            }
            var d = Data(count: 100_000), h = Data(count: 296)
            d[0..<4] = Data("ASAV".utf8)
            d[8..<12] = le(i)
            h[0..<4] = le(6)
            h[4..<8] = le(d.count)
            h[16..<20] = le(time)
            d[32..<40] = h.subdata(in:16..<24)
            d[40..<(40 + label.count)] = label
            h[36..<(36 + label.count)] = label
            let id = hash(d)
            rows[i]["id"] = id
            rows[i]["header"] = hash(h)
            rows[i]["bytes"] = d.count
            let dir = library.appendingPathComponent("Items/\(id)")
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try d.write(to:dir.appendingPathComponent("0"),options:.withoutOverwriting)
            try h.write(to:dir.appendingPathComponent("1"),options:.withoutOverwriting)
            if let slot = rows[i]["primary"] as? Int {
                let target = provider.appendingPathComponent(folderName(slot)).appendingPathComponent("v1")
                try fm.createDirectory(at:target.deletingLastPathComponent(),withIntermediateDirectories:false)
                try fm.copyItem(at:dir,to:target)
                let key = String(format:"SARC%04d",slot)
                var fields = Data()
                for field in [key,key,"Save Game Data","Save Game Header"] {
                    fields.append(le(field.utf8.count))
                    fields.append(contentsOf:field.utf8)
                }
                try fields.write(to:target.appendingPathComponent("manifest"),options:.withoutOverwriting)
            }
        }
        let json = try JSONSerialization.data(withJSONObject:rows)
        try json.write(to:library.appendingPathComponent("Catalog.json"),options:.withoutOverwriting)
    }
    static func run() throws {
        guard CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--fixture" else {
            throw SaveProblem("Use scripts/build-saves.sh --test")
        }
        let cwd = URL(fileURLWithPath:fm.currentDirectoryPath).resolvingSymlinksInPath()
        try expect(cwd.lastPathComponent.hasPrefix("save-build.") && cwd.deletingLastPathComponent().lastPathComponent == "build",
                   "expected a dedicated build directory")
        let root = cwd.appendingPathComponent("PlusSaves-QA-" + UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:root) }
        let provider = root.appendingPathComponent("Saves/7952987A/saves/0009000000000001/00000000-0000-0000-0000-00007952987a")
        let run = root.appendingPathComponent("TestRun")
        let data = root.appendingPathComponent("SaveLibrary")
        let initial = root.appendingPathComponent("before")
        for path in [provider,run,root.appendingPathComponent("Backups")] {
            try fm.createDirectory(at:path,withIntermediateDirectories:true)
        }
        try fixture(catalog:URL(fileURLWithPath:CommandLine.arguments[2]),library:data,provider:provider)
        let store=try Store(plus:root,run:run,index:data.appendingPathComponent("Catalog.json"))
        try fm.copyItem(at:store.saves,to:initial)
        let src = initial.appendingPathComponent("7952987A/saves/0009000000000001/00000000-0000-0000-0000-00007952987a")
        try expect(store.all.count==133 && store.all.filter(\.featured).count==30,"catalogue size")
        for item in store.all { _ = try store.material(item) }
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let m=Selection(store)
        try expect(m.state.installed.count==5,"core set")
        try expect(m.item?.primary==0,"initial selection")
        let entries = store.all.filter { $0.primary == nil && $0.featured }
        try expect(entries.count>=4,"extras")
        let first=entries.first(where: { $0.progress=="99%" }) ?? entries[0]
        let second=entries.first(where: { $0.progress=="82%" }) ?? entries[1]
        let third=entries.first(where: { $0.progress=="37%" }) ?? entries[2]
        try snapshot(m,width:878,at:cwd.appendingPathComponent("primary.png"))
        m.selected=first.id
        try snapshot(m,width:810,at:cwd.appendingPathComponent("choose.png"))
        m.scope=1
        m.query="Конец пути"
        try expect(!m.list.isEmpty && m.list.allSatisfy{$0.name.contains("Конец пути")},"mission search")
        m.query="99%"
        try expect(m.list.contains(first),"percentage search")
        m.scope=2; m.query=""
        try expect(m.list.count==5,"installed list")
        let original=try store.state()
        guard let vacant=original.choice else { throw SaveProblem("No free test slot") }
        try expect(vacant.index==5 && vacant.previous==nil,"first spare")
        let fakeSession=run.appendingPathComponent("run-fake")
        try fm.createDirectory(at:fakeSession,withIntermediateDirectories:false)
        try rejected { try store.put(first,in:vacant) }
        try fm.removeItem(at:fakeSession)
        try rejected { try store.put(store.all.first(where:{$0.primary==4})!,in:vacant) }
        try rejected { try store.put(first,in:Choice(index:15,previous:nil)) }
        try rejected { try store.put(first,in:Choice(index:0,previous:nil)) }
        try expect(try !store.gameBusy(),"mock game stopped")
        let backup = try store.put(first,in:vacant)
        try expect(fm.contentsEqual(atPath:backup.path,andPath:initial.path),"initial backup")
        let restored = root.appendingPathComponent("restored")
        try fm.copyItem(at:backup,to:restored)
        try expect(fm.contentsEqual(atPath:restored.path,andPath:initial.path),"backup round trip")
        try rejected { try store.put(second,in:vacant) }
        let inserted=try store.state()
        try expect(inserted.installed[first.id]==5 && inserted.choice?.previous==first.id,"first choice")
        try store.put(second,in:inserted.choice!)
        let swapped=try store.state()
        try expect(swapped.installed[first.id]==nil && swapped.installed[second.id]==5,"swap")
        let slot=provider.appendingPathComponent(folderName(5))
        try fm.moveItem(at:slot.appendingPathComponent("v1"),to:slot.appendingPathComponent("v2"))
        try rejected { try store.put(third,in:swapped.choice!) }
        let changed=try store.state()
        try expect(changed.choice==Choice(index:6,previous:nil),"slot with a personal edit protected")
        try store.put(third,in:changed.choice!)
        try expect(fm.fileExists(atPath:slot.appendingPathComponent("v2/manifest").path),"never overwrite personal data")
        let staged = root.appendingPathComponent("ready")
        try fm.copyItem(at:provider,to:staged)
        let slot2=provider.appendingPathComponent(folderName(6))
        try Data("user".utf8).write(to:slot2.appendingPathComponent("v1/user-file"))
        for i in 7...14 {
            try fm.createDirectory(at:provider.appendingPathComponent(folderName(i)),withIntermediateDirectories:false)
        }
        try expect(try store.state().choice==nil,"full provider guard")
        for name in try fm.contentsOfDirectory(atPath:src.path) {
            try expect(fm.contentsEqual(atPath:src.appendingPathComponent(name).path,
                                        andPath:provider.appendingPathComponent(name).path),name)
        }
        let p=data.appendingPathComponent("Items/\(first.id)/0")
        try Data([1,2,3]).write(to:p)
        try rejected { _ = try store.material(first) }
        print("PASS: no live writes. Search, 5 core slots, import, verified backups, swap, changed-slot guard, full/busy/stale/duplicate and corruption guards.")
    }
}
#endif
