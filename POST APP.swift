import SwiftUI
import AppKit

// Simple macOS social app (single-file). Save as Untitled-1.swift and run in Xcode macOS App target.

@main
struct SocialApp: App {
    @StateObject private var vm = AppViewModel()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vm)
                .frame(minWidth: 900, minHeight: 600)
        }
    }
}

// MARK: - Models

struct User: Identifiable, Codable, Equatable {
    let id: UUID
    var username: String
    var displayName: String
}

struct Post: Identifiable, Codable {
    let id: UUID
    let authorId: UUID
    var authorName: String
    var content: String
    var imageFilename: String?
    var date: Date
    var groupId: UUID?
}

struct GroupModel: Identifiable, Codable {
    let id: UUID
    var name: String
    var memberIds: [UUID]
}

struct Message: Identifiable, Codable {
    let id: UUID
    let fromId: UUID
    let toId: UUID
    var text: String
    var imageFilename: String?
    var date: Date
}

// MARK: - ViewModel with persistence

final class AppViewModel: ObservableObject {
    @Published var users: [User] = []
    @Published var posts: [Post] = []
    @Published var groups: [GroupModel] = []
    @Published var messages: [Message] = []
    @Published var currentUser: User?

    private let folderURL: URL

    init() {
        let fm = FileManager.default
        if let appSupport = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) {
            let folder = appSupport.appendingPathComponent("SimpleSocialApp", isDirectory: true)
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            folderURL = folder
        } else {
            folderURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("SimpleSocialApp", isDirectory: true)
            try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
        loadAll()
    }

    // Persistence
    private func fileURL(_ name: String) -> URL { folderURL.appendingPathComponent(name) }

    func saveAll() {
        save(users, to: "users.json")
        save(posts, to: "posts.json")
        save(groups, to: "groups.json")
        save(messages, to: "messages.json")
    }

    private func save<T: Encodable>(_ obj: T, to name: String) {
        let url = fileURL(name)
        do {
            let data = try JSONEncoder().encode(obj)
            try data.write(to: url)
        } catch {
            print("Save error: \(error)")
        }
    }

    private func loadAll() {
        users = load([User].self, from: "users.json") ?? []
        posts = load([Post].self, from: "posts.json") ?? []
        groups = load([GroupModel].self, from: "groups.json") ?? []
        messages = load([Message].self, from: "messages.json") ?? []
    }

    private func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        let url = fileURL(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(type, from: data)
        } catch {
            print("Load error: \(error)")
            return nil
        }
    }

    // User management
    func createUser(username: String, displayName: String) -> User {
        let u = User(id: UUID(), username: username, displayName: displayName)
        users.append(u)
        saveAll()
        return u
    }

    func login(username: String) -> Bool {
        guard let u = users.first(where: { $0.username == username }) else { return false }
        currentUser = u
        return true
    }

    func logout() {
        currentUser = nil
    }

    // Groups
    func createGroup(name: String, creator: User) {
        let g = GroupModel(id: UUID(), name: name, memberIds: [creator.id])
        groups.append(g)
        saveAll()
    }

    func joinGroup(_ group: GroupModel, user: User) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        if !groups[idx].memberIds.contains(user.id) {
            groups[idx].memberIds.append(user.id)
            saveAll()
        }
    }

    // Posts
    func createPost(content: String, image: NSImage?, groupId: UUID? = nil) {
        guard let u = currentUser else { return }
        var filename: String? = nil
        if let img = image {
            filename = saveImage(img)
        }
        let p = Post(id: UUID(), authorId: u.id, authorName: u.displayName, content: content, imageFilename: filename, date: Date(), groupId: groupId)
        posts.insert(p, at: 0)
        saveAll()
    }

    // Messaging
    func sendMessage(to: User, text: String, image: NSImage? = nil) {
        guard let from = currentUser else { return }
        var filename: String? = nil
        if let img = image {
            filename = saveImage(img)
        }
        let m = Message(id: UUID(), fromId: from.id, toId: to.id, text: text, imageFilename: filename, date: Date())
        messages.append(m)
        saveAll()
    }

    func conversation(with user: User) -> [Message] {
        guard let me = currentUser else { return [] }
        return messages.filter { ($0.fromId == me.id && $0.toId == user.id) || ($0.fromId == user.id && $0.toId == me.id) }.sorted(by: { $0.date < $1.date })
    }

    // Images
    func saveImage(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { return nil }
        let name = UUID().uuidString + ".jpg"
        let url = folderURL.appendingPathComponent(name)
        do {
            try data.write(to: url)
            return name
        } catch {
            print("Image save error: \(error)")
            return nil
        }
    }

    func loadImage(named: String?) -> NSImage? {
        guard let name = named else { return nil }
        let url = folderURL.appendingPathComponent(name)
        return NSImage(contentsOf: url)
    }
}

// MARK: - Views

struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel
    var body: some View {
        Group {
            if vm.currentUser == nil {
                LoginView()
            } else {
                MainShellView()
            }
        }
        .animation(.default, value: vm.currentUser)
    }
}

struct LoginView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var username = ""
    @State private var displayName = ""
    var body: some View {
        VStack(spacing: 16) {
            Text("Simple Social").font(.largeTitle)
            HStack {
                VStack(alignment: .leading) {
                    Text("Existing users:")
                    List {
                        ForEach(vm.users) { u in
                            Button(u.displayName + " (\(u.username))") {
                                vm.currentUser = u
                            }.buttonStyle(PlainButtonStyle())
                        }
                    }
                    .frame(height: 150)
                }
                VStack(alignment: .leading) {
                    Text("Create account:")
                    TextField("username", text: $username)
                    TextField("display name", text: $displayName)
                    Button("Create and Login") {
                        guard !username.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let new = vm.createUser(username: username.trimmingCharacters(in: .whitespaces), displayName: displayName.isEmpty ? username : displayName)
                        vm.currentUser = new
                    }
                }
                .frame(width: 260)
            }
        }
        .padding()
    }
}

enum SidebarSelection: String, CaseIterable, Identifiable {
    case feed, groups, messages, profile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .feed: return "Feed"
        case .groups: return "Groups"
        case .messages: return "Messages"
        case .profile: return "Profile"
        }
    }
}

struct MainShellView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var selection: SidebarSelection = .feed
    var body: some View {
        NavigationView {
            List {
                ForEach(SidebarSelection.allCases) { item in
                    Button(action: { selection = item }) {
                        Label(item.title, systemImage: iconName(for: item))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.vertical, 4)
                }
                Divider()
                Button("Logout") { vm.logout() }
            }
            .listStyle(SidebarListStyle())
            .frame(minWidth: 180)
            DetailContent(selection: $selection)
        }
    }

    func iconName(for s: SidebarSelection) -> String {
        switch s {
        case .feed: return "house"
        case .groups: return "person.3"
        case .messages: return "message"
        case .profile: return "person.crop.circle"
        }
    }
}

struct DetailContent: View {
    @Binding var selection: SidebarSelection
    var body: some View {
        switch selection {
        case .feed: FeedView(groupContext: nil)
        case .groups: GroupsRootView()
        case .messages: MessagesRootView()
        case .profile: ProfileView()
        }
    }
}

// Feed
struct FeedView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var text = ""
    @State private var image: NSImage?
    var groupContext: GroupModel?

    var body: some View {
        VStack {
            HStack {
                Text("Feed").font(.title)
                Spacer()
                if let g = groupContext {
                    Text("Group: \(g.name)").font(.subheadline)
                }
            }.padding([.top, .horizontal])
            HStack {
                TextEditor(text: $text)
                    .frame(minHeight: 80)
                    .border(Color.gray)
                VStack {
                    if let img = image {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 160, height: 120)
                            .border(Color.gray)
                    } else {
                        Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [5])).frame(width: 160, height: 120).overlay(Text("No Image"))
                    }
                    Button("Pick Image") { pickImage() }
                    Button("Clear Image") { image = nil }
                }.padding(.leading)
            }.padding()
            HStack {
                Spacer()
                Button("Post") {
                    vm.createPost(content: text, image: image, groupId: groupContext?.id)
                    text = ""
                    image = nil
                }
                .keyboardShortcut(.return, modifiers: .command)
            }.padding(.horizontal)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(vm.posts.filter { p in
                        if let gid = groupContext?.id { return p.groupId == gid }
                        return p.groupId == nil
                    }) { p in
                        PostRow(post: p)
                            .padding(.horizontal)
                    }
                }.padding(.vertical)
            }
        }
    }

    func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedFileTypes = ["png", "jpg", "jpeg", "heic", "tiff"]
        panel.allowsMultipleSelection = false
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else { return }
            if let img = NSImage(contentsOf: url) {
                image = img
            }
        }
    }
}

struct PostRow: View {
    @EnvironmentObject var vm: AppViewModel
    var post: Post
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(post.authorName).font(.headline)
                Text(post.date, style: .time).font(.caption).foregroundColor(.secondary)
                Spacer()
                if let gid = post.groupId, let g = vm.groups.first(where: { $0.id == gid }) {
                    Text("in \(g.name)").font(.caption).foregroundColor(.secondary)
                }
            }
            Text(post.content)
            if let fn = post.imageFilename, let img = vm.loadImage(named: fn) {
                Image(nsImage: img).resizable().scaledToFit().frame(maxHeight: 300)
            }
            Divider()
        }
    }
}

// Groups
struct GroupsRootView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var newGroupName = ""
    @State private var selectedGroup: GroupModel?
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                HStack {
                    Text("Groups").font(.title)
                    Spacer()
                }
                HStack {
                    TextField("New group name", text: $newGroupName)
                    Button("Create") {
                        guard let u = vm.currentUser, !newGroupName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        vm.createGroup(name: newGroupName, creator: u)
                        newGroupName = ""
                    }
                }
                List(selection: $selectedGroup) {
                    ForEach(vm.groups) { g in
                        Button(action: { selectedGroup = g }) {
                            HStack {
                                Text(g.name)
                                Spacer()
                                Text("\(g.memberIds.count) members").font(.caption).foregroundColor(.secondary)
                            }
                        }.buttonStyle(PlainButtonStyle())
                    }
                }.frame(minWidth: 220)
            }.padding()
            Divider()
            if let grp = selectedGroup {
                GroupDetailView(group: grp)
            } else {
                Text("Select a group to view posts").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct GroupDetailView: View {
    @EnvironmentObject var vm: AppViewModel
    var group: GroupModel
    @State private var joinStatus: String = ""
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(group.name).font(.title)
                Spacer()
                Button(action: {
                    guard let u = vm.currentUser else { return }
                    vm.joinGroup(group, user: u)
                    joinStatus = "Joined"
                }) {
                    Text("Join")
                }
            }
            Divider()
            FeedView(groupContext: group)
        }.padding()
    }
}

// Messages
struct MessagesRootView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var selectedUser: User?
    var body: some View {
        HStack {
            VStack {
                Text("Conversations").font(.title)
                List {
                    ForEach(vm.users.filter { $0.id != vm.currentUser?.id }) { u in
                        Button(action: { selectedUser = u }) {
                            HStack {
                                Text(u.displayName)
                                Spacer()
                                let conv = vm.conversation(with: u)
                                if let last = conv.last {
                                    Text(last.text.prefix(30)).lineLimit(1).foregroundColor(.secondary).font(.caption)
                                }
                            }
                        }.buttonStyle(PlainButtonStyle())
                    }
                }
            }.frame(minWidth: 240)
            Divider()
            if let other = selectedUser {
                ConversationView(other: other)
            } else {
                Text("Select a user to chat").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct ConversationView: View {
    @EnvironmentObject var vm: AppViewModel
    var other: User
    @State private var text = ""
    @State private var image: NSImage?
    var body: some View {
        VStack {
            HStack { Text("Chat with \(other.displayName)").font(.title); Spacer() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(vm.conversation(with: other)) { m in
                        HStack {
                            if m.fromId == vm.currentUser?.id { Spacer() }
                            VStack(alignment: .leading) {
                                Text((m.fromId == vm.currentUser?.id) ? "You" : other.displayName).font(.caption).foregroundColor(.secondary)
                                Text(m.text)
                                if let fn = m.imageFilename, let img = vm.loadImage(named: fn) {
                                    Image(nsImage: img).resizable().scaledToFit().frame(maxWidth: 300, maxHeight: 200)
                                }
                                Text(m.date, style: .time).font(.caption2).foregroundColor(.secondary)
                            }
                            if m.fromId != vm.currentUser?.id { Spacer() }
                        }
                    }
                }.padding()
            }
            Divider()
            HStack {
                TextField("Message...", text: $text)
                if let img = image {
                    Image(nsImage: img).resizable().scaledToFit().frame(width: 80, height: 60)
                }
                Button("Pick Image") { pickImage() }
                Button("Send") {
                    vm.sendMessage(to: other, text: text, image: image)
                    text = ""
                    image = nil
                }
                .keyboardShortcut(.return, modifiers: .command)
            }.padding()
        }.padding()
    }

    func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedFileTypes = ["png", "jpg", "jpeg", "heic", "tiff"]
        panel.allowsMultipleSelection = false
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else { return }
            if let img = NSImage(contentsOf: url) {
                image = img
            }
        }
    }
}

// Profile
struct ProfileView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var newName = ""
    var body: some View {
        VStack(alignment: .leading) {
            if let me = vm.currentUser {
                HStack {
                    Text("Profile").font(.largeTitle)
                    Spacer()
                }
                Text("Username: \(me.username)")
                Text("Display name: \(me.displayName)")
                TextField("Change display name", text: $newName)
                Button("Update") {
                    guard let idx = vm.users.firstIndex(where: { $0.id == me.id }) else { return }
                    vm.users[idx].displayName = newName.isEmpty ? vm.users[idx].username : newName
                    vm.currentUser = vm.users[idx]
                    vm.saveAll()
                    newName = ""
                }
                Divider()
                Text("Your posts:").font(.headline)
                List {
                    ForEach(vm.posts.filter { $0.authorId == me.id }) { p in
                        VStack(alignment: .leading) {
                            Text(p.content).lineLimit(2)
                            Text(p.date, style: .date).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            } else {
                Text("No user")
            }
            Spacer()
        }.padding()
    }
}