import SwiftUI
import AppIntents

/// 系统卡片（App Intents Snippet）用的识别结果信息：由网页后台识别返回的 result.card 解析而来
struct LedgerCardInfo {
    var type: String = "info"
    var billId: Int = 0
    var draftId: Int = 0
    var catText: String = ""
    var amountText: String = ""
    var merchant: String = ""
    var timeText: String = ""
    var ruleText: String = ""
    var noteText: String = ""
    /// 被判重复的账单载荷 JSON（点「仍然要记」时回传给网页强制补记）
    var dupJson: String = ""

    init(type: String = "info", billId: Int = 0, draftId: Int = 0, catText: String = "", amountText: String = "",
         merchant: String = "", timeText: String = "", ruleText: String = "", noteText: String = "", dupJson: String = "") {
        self.type = type
        self.billId = billId
        self.draftId = draftId
        self.catText = catText
        self.amountText = amountText
        self.merchant = merchant
        self.timeText = timeText
        self.ruleText = ruleText
        self.noteText = noteText
        self.dupJson = dupJson
    }

    init?(json: String) {
        guard let data = json.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data, options: []),
              let obj = raw as? [String: Any],
              let res = obj["result"] as? [String: Any],
              let c = res["card"] as? [String: Any] else { return nil }
        type = (c["type"] as? String) ?? "info"
        catText = (c["catText"] as? String) ?? ""
        amountText = (c["amountText"] as? String) ?? ""
        merchant = (c["merchant"] as? String) ?? ""
        timeText = (c["timeText"] as? String) ?? ""
        ruleText = (c["ruleText"] as? String) ?? ""
        noteText = (c["noteText"] as? String) ?? ""
        dupJson = (c["dupJson"] as? String) ?? ""
        if let n = c["billId"] as? NSNumber { billId = n.intValue }
        if let s = c["billId"] as? String, let n = Int(s) { billId = n }
        if let n = c["draftId"] as? NSNumber { draftId = n.intValue }
        if let s = c["draftId"] as? String, let n = Int(s) { draftId = n }
    }
}

/// 确认卡片（Confirmation Snippet）的内容视图：
/// 只负责展示识别结果；底部两个按钮由系统根据 ConfirmationActionName 提供
/// （左灰「去查看账单/查看账单/去确认/知道了」、右蓝「知道了/仍然要记」），点任一个系统都会收起卡片。
@available(iOS 26.0, *)
struct LedgerConfirmSnippetIntent: SnippetIntent {
    static var title: LocalizedStringResource = "记账结果"

    @Parameter(title: "类型") var type: String
    @Parameter(title: "账单ID") var billId: Int
    @Parameter(title: "草稿ID") var draftId: Int
    @Parameter(title: "分类") var catText: String
    @Parameter(title: "金额") var amountText: String
    @Parameter(title: "商户") var merchant: String
    @Parameter(title: "时间") var timeText: String
    @Parameter(title: "规则") var ruleText: String
    @Parameter(title: "提示") var noteText: String
    @Parameter(title: "重复数据") var dupJson: String

    init() {}

    init(info: LedgerCardInfo) {
        type = info.type
        billId = info.billId
        draftId = info.draftId
        catText = info.catText
        amountText = info.amountText
        merchant = info.merchant
        timeText = info.timeText
        ruleText = info.ruleText
        noteText = info.noteText
        dupJson = info.dupJson
    }

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let info = LedgerCardInfo(type: type, billId: billId, draftId: draftId, catText: catText, amountText: amountText,
                                  merchant: merchant, timeText: timeText, ruleText: ruleText, noteText: noteText, dupJson: dupJson)
        return .result(view: LedgerResultCardView(info: info))
    }
}

@available(iOS 26.0, *)
struct LedgerResultCardView: View {
    let info: LedgerCardInfo

    private let ink = Color(red: 0.11, green: 0.11, blue: 0.12)
    private let blue = Color(red: 0.184, green: 0.365, blue: 0.965)
    private let line = Color(red: 0.90, green: 0.91, blue: 0.94)

    private var footnote: String {
        if info.type == "posted" {
            return "已记入账本，想修改点左下角「去查看账单」"
        }
        if info.type == "many" {
            return "已全部入账，点左下角「查看账单」进列表逐条核对"
        }
        if info.type == "draft" {
            return "已放入草稿箱，点左下角「去确认」核对分类后入账"
        }
        return ""
    }

    /// 重复账单卡片里的摘要行：分类 · 商户 · 金额
    private var dupDetail: String {
        var parts: [String] = []
        if !info.catText.isEmpty { parts.append(info.catText) }
        if !info.merchant.isEmpty { parts.append(info.merchant) }
        if !info.amountText.isEmpty { parts.append(info.amountText) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Group {
            if info.type == "dup" {
                dupCard
            } else {
                resultCard
            }
        }
        .frame(maxWidth: 340)
        .background(Color(red: 0.98, green: 0.98, blue: 0.99))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(line, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// 重复账单卡片（像咔皮一样：图标 + 「该记录已存在，不会重复记账」+ 时间）
    private var dupCard: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("📋")
                .font(.system(size: 38))
            VStack(alignment: .leading, spacing: 4) {
                Text("该记录已存在，不会重复记账")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !dupDetail.isEmpty {
                    Text(dupDetail)
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !info.timeText.isEmpty {
                    Text(info.timeText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(info.catText.isEmpty ? "识别结果" : info.catText)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(ink)
                Spacer(minLength: 8)
                if !info.amountText.isEmpty {
                    Text(info.amountText)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(blue)
                }
            }
            if !info.merchant.isEmpty || !info.timeText.isEmpty {
                HStack(alignment: .center, spacing: 6) {
                    if !info.merchant.isEmpty {
                        Text(info.merchant)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if !info.timeText.isEmpty {
                        Text(info.timeText)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
            }
            if !info.ruleText.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Text("⚡").font(.system(size: 12))
                    Text(info.ruleText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !info.noteText.isEmpty {
                Text(info.noteText)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !footnote.isEmpty {
                Text(footnote)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }
}
