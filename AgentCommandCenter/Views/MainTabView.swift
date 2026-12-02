import SwiftUI

enum AppTab: Hashable {
    case dashboard
    case agentChat
    case knowledge
    case profile
}

struct MainTabView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @StateObject private var dashboardVM = DashboardViewModel()
    @StateObject private var chatVM = AgentChatViewModel()
    @StateObject private var kbVM = KnowledgeBaseViewModel()
    @State private var selectedTab: AppTab = .dashboard

    // Track last-seen counts so badges clear when the user visits a tab
    @State private var seenTaskCount: Int = 0
    @State private var seenDocCount: Int = 0

    private var unreadTaskBadge: Int {
        selectedTab == .dashboard ? 0 : max(0, dashboardVM.tasks.count - seenTaskCount)
    }

    private var unreadDocBadge: Int {
        selectedTab == .knowledge ? 0 : max(0, kbVM.documents.count - seenDocCount)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Dashboard", systemImage: "checklist", value: .dashboard) {
                NavigationStack {
                    DashboardTabView(dashboardVM: dashboardVM)
                }
            }
            .badge(unreadTaskBadge)

            Tab("Agent", systemImage: "cpu.fill", value: .agentChat) {
                NavigationStack {
                    AgentChatTabView(chatVM: chatVM) {
                        if let token = authVM.authToken {
                            await dashboardVM.loadTasks(token: token)
                        }
                    }
                }
            }

            Tab("Knowledge", systemImage: "books.vertical.fill", value: .knowledge) {
                NavigationStack {
                    KnowledgeBaseView(kbVM: kbVM)
                }
            }
            .badge(unreadDocBadge)

            Tab("Profile", systemImage: "person.fill", value: .profile) {
                NavigationStack {
                    ProfileTabView()
                }
            }
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .dashboard {
                seenTaskCount = dashboardVM.tasks.count
            } else if newTab == .knowledge {
                seenDocCount = kbVM.documents.count
            }
        }
        .onChange(of: dashboardVM.tasks.count) { _, newCount in
            if selectedTab == .dashboard || newCount < seenTaskCount {
                seenTaskCount = newCount
            }
        }
        .onChange(of: kbVM.documents.count) { _, newCount in
            if selectedTab == .knowledge || newCount < seenDocCount {
                seenDocCount = newCount
            }
        }
        .task {
            if let token = authVM.authToken {
                await dashboardVM.loadTasks(token: token)
                await kbVM.loadDocuments(token: token)
                seenTaskCount = dashboardVM.tasks.count
                seenDocCount = kbVM.documents.count
            }
        }
    }
}


// MARK: - 1. Dashboard Tab View
struct DashboardTabView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @ObservedObject var dashboardVM: DashboardViewModel

    var body: some View {
        Group {
            if dashboardVM.isLoading && dashboardVM.tasks.isEmpty {
                ProgressView("Loading tasks...")
            } else if dashboardVM.tasks.isEmpty {
                ContentUnavailableView(
                    "No Tasks Queued",
                    systemImage: "tray",
                    description: Text("Ask your Agent in the next tab to queue a task.")
                )
            } else {
                List {
                    ForEach(dashboardVM.tasks) { task in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title)
                                .font(.headline)
                            Text(task.status)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        guard let token = authVM.authToken else { return }
                        Task {
                            await dashboardVM.deleteTask(at: offsets, token: token)
                        }
                    }
                }
                .refreshable {
                    if let token = authVM.authToken {
                        await dashboardVM.loadTasks(token: token)
                    }
                }
            }
        }
        .navigationTitle("Tasks")
    }
}

// MARK: - 2. Agent Chat Tab View
struct AgentChatTabView: View {
    @ObservedObject var chatVM: AgentChatViewModel
    var onTaskUpdated: () async -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(chatVM.messages) { msg in
                            HStack {
                                if msg.isUser { Spacer() }
                                Text(msg.text)
                                    .padding(12)
                                    .background(msg.isUser ? Color.blue : Color(.secondarySystemBackground))
                                    .foregroundStyle(msg.isUser ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                if !msg.isUser { Spacer() }
                            }
                            .id(msg.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: chatVM.messages.count) { _, _ in
                    if let lastId = chatVM.messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 10) {
                TextField("Command n8n + Gemini agent...", text: $chatVM.currentInput)
                    .textFieldStyle(.roundedBorder)
                    .disabled(chatVM.isSending)

                Button {
                    Task {
                        await chatVM.sendMessage(onTaskUpdated: onTaskUpdated)
                    }
                } label: {
                    if chatVM.isSending {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                }
                .disabled(chatVM.currentInput.trimmingCharacters(in: .whitespaces).isEmpty || chatVM.isSending)
            }
            .padding()
        }
        .navigationTitle("Agent Chat")
    }
}

// MARK: - 3. Profile & Sign Out Tab View
struct ProfileTabView: View {
    @EnvironmentObject var authVM: AuthViewModel

    var body: some View {
        Form {
            Section("Account") {
                LabeledContent("Email", value: authVM.email.isEmpty ? "Authenticated User" : authVM.email)
                LabeledContent("Gateway", value: "FastAPI + n8n")
            }

            Section {
                Button(role: .destructive) {
                    authVM.logout()
                } label: {
                    HStack {
                        Spacer()
                        Text("Sign Out")
                            .bold()
                        Spacer()
                    }
                }
            }
        }
        .navigationTitle("Profile")
    }
}

#Preview {
    MainTabView()
        .environmentObject(AuthViewModel())
}
