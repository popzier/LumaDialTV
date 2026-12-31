import SwiftUI
import CoreImage.CIFilterBuiltins

struct OfficialPage: Identifiable {
    let title: String
    let subtitle: String
    let url: URL
    var id: URL { url }

    static let pages: [OfficialPage] = {
        var pages = [OfficialPage(title: "央视频", subtitle: "电视首页 · 央视 / 卫视", url: URL(string: "https://www.yangshipin.cn/tv/home")!)]
        let channels = [
            ("1", "综合", "1"), ("2", "财经", "2"), ("3", "综艺", "3"), ("4", "中文国际 · 亚洲", "4"),
            ("5", "体育", "5"), ("5+", "体育赛事", "5plus"), ("6", "电影", "6"), ("7", "国防军事", "7"),
            ("8", "电视剧", "8"), ("9", "纪录", "jilu"), ("10", "科教", "10"), ("11", "戏曲", "11"),
            ("12", "社会与法", "12"), ("13", "新闻", "13"), ("14", "少儿", "child"), ("15", "音乐", "15"),
            ("16", "奥林匹克", "16"), ("17", "农业农村", "17"), ("4", "中文国际 · 欧洲", "europe"), ("4", "中文国际 · 美洲", "america")
        ]
        for (number, name, path) in channels {
            pages.append(OfficialPage(title: "CCTV-\(number)", subtitle: name, url: URL(string: "https://tv.cctv.com/live/cctv\(path)/")!))
        }
        return pages
    }()
}

struct OfficialDirectory: View {
    @Environment(\.openURL) var open
    @State private var selected: OfficialPage?
    var body: some View {
        #if !os(macOS)
        Text("选择频道后，用手机扫码打开官方页面。订阅中的央视直播可在本机播放。")
            .font(.ui(size: u(16))).foregroundStyle(Color.muted)
        #else
        Text("点击后在浏览器打开央视频或央视网。订阅中的央视直播可在播放器内观看。")
            .font(.ui(size: 16)).foregroundStyle(Color.muted)
        #endif
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: u(16)), count: 4), spacing: u(16)) {
                ForEach(OfficialPage.pages) { page in
                    Button {
                        #if !os(macOS)
                        selected = page
                        #else
                        open(page.url)
                        #endif
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: u(8)) {
                                Text(page.title).font(.ui(size: u(21), weight: .bold, design: .rounded))
                                Text(page.subtitle).font(.ui(size: u(15))).foregroundStyle(Color.muted).lineLimit(1)
                            }
                            Spacer()
                            #if !os(macOS)
                            Image(systemName: "qrcode").font(.ui(size: u(18)))
                            #else
                            Image(systemName: "arrow.up.right").font(.ui(size: 15))
                            #endif
                        }.padding(.horizontal, u(19)).frame(height: u(90))
                    }.buttonStyle(TileStyle(selected: page.id == OfficialPage.pages.first?.id))
                }
            }.padding(u(5))
        }
        #if !os(macOS)
        .sheet(item: $selected) { page in
            VStack(spacing: u(18)) {
                Text(page.title + "  " + page.subtitle).font(.ui(size: u(25), weight: .bold))
                if let code = qrCode(page.url) {
                    Image(decorative: code, scale: 1).interpolation(.none).resizable().frame(width: u(224), height: u(224))
                        .padding(u(24)).background(.white, in: RoundedRectangle(cornerRadius: u(18)))
                }
                Text("使用手机扫码，在官方网站观看").font(.ui(size: u(17))).foregroundStyle(Color.muted)
                Text(page.url.absoluteString).font(.ui(size: u(14), design: .monospaced))
                Action("返回", "chevron.backward") { selected = nil }
            }.padding(u(28))
        }
        #endif
    }
    #if !os(macOS)
    private func qrCode(_ url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        guard let image = filter.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }
    #endif
}
