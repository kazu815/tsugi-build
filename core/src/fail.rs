//! One error type, with a stable code the app can act on and a Japanese sentence it can show.

use isideload::SideloadError;
use rootcause::Report;
use serde::Serialize;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum Code {
    Busy,
    Cancelled,
    NeedsSignIn,
    WrongPassword,
    AppleRefused,
    NeedsPairing,
    PairingRefused,
    NoWifi,
    NoLink,
    NoInternet,
    AppIdLimit,
    CertLimit,
    DeviceAppLimit,
    BadIpa,
    SlotsFull,
    NotInstalled,
    Interrupted,
    OtherSelf,
    Broken,
    Other,
}

#[derive(Debug, Clone, Serialize)]
pub struct Fail {
    pub code: Code,
    /// For the log and the "details" disclosure: never a password, code or key.
    pub detail: String,
}

pub type Result<T> = std::result::Result<T, Fail>;

pub fn fail(code: Code, detail: impl Into<String>) -> Fail {
    Fail { code, detail: detail.into() }
}

impl Fail {
    pub fn message(&self) -> &'static str {
        match self.code {
            Code::Busy => "ほかの作業が終わるまで待ってください。",
            Code::Cancelled => "中止しました。",
            Code::NeedsSignIn => "Apple IDでもう一度サインインしてください。",
            Code::WrongPassword => "Apple IDかパスワードが違うようです。",
            Code::AppleRefused => "Appleがサインインを受け付けませんでした。少し時間をおいて、もう一度試してください。",
            Code::NeedsPairing => "接続用ファイルがまだありません。設定から読み込んでください。",
            Code::PairingRefused => "接続用ファイルが使えなくなりました。設定の「iPadだけで作り直す」で直せます。",
            Code::NoWifi => "Wi-Fiにつないでから、もう一度試してください。",
            Code::NoLink => "このiPadに接続できませんでした。Wi-Fiと、ローカルネットワークの許可を確認してください。",
            Code::NoInternet => "インターネットに接続できませんでした。",
            Code::AppIdLimit => "Appleの上限（7日間で10個のApp ID）に達しています。数日おいて試してください。",
            Code::CertLimit => "証明書の数が上限です。アプリを開いて、使っていない証明書を選んで消してください。",
            Code::DeviceAppLimit => "無料のApple IDで入れられるアプリは3つまでです。使わないアプリを消してから試してください。",
            Code::BadIpa => "このIPAは読み込めませんでした。",
            Code::SlotsFull => "登録できるアプリは2つまでです。",
            Code::NotInstalled => "このアプリはiPadに入っていません。もう一度入れてください。",
            Code::Interrupted => "証明書が新しくなったので、署名し直しが必要です。「いま更新する」を押してください。",
            Code::OtherSelf => "このままだとTsugiが2つに分かれるので止めました。PCで入れたときと同じApple IDでサインインし、署名していないTsugi.ipaを選んでください。",
            Code::Broken => "Tsugiの中で問題が起きて止まりました。Tsugiを一度閉じて開き直し、もう一度試してください。続くときは、設定の「動作の記録」を共有して知らせてください。",
            Code::Other => "うまくいきませんでした。もう一度試してください。",
        }
    }
}

impl std::fmt::Display for Fail {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{} ({:?}: {})", self.message(), self.code, self.detail)
    }
}

impl std::error::Error for Fail {}

/// The first few lines of an error chain, on one line.
fn squeeze(text: &str) -> String {
    let mut out = String::new();
    for line in text.lines().map(|l| l.trim_matches([' ', '│', '├', '╰', '─', '●', '╴', '•'])).filter(|l| !l.is_empty()) {
        if !out.is_empty() {
            out.push_str(" / ");
        }
        out.push_str(line);
        if out.chars().count() > 500 {
            return out.chars().take(500).collect();
        }
    }
    out
}

impl From<Report> for Fail {
    fn from(report: Report) -> Self {
        let mut code = Code::Other;
        for node in report.iter_reports() {
            if let Some(e) = node.downcast_current_context::<SideloadError>() {
                code = match e {
                    SideloadError::AuthWithMessage(-20101 | -20970 | -22406, _) => Code::WrongPassword,
                    SideloadError::AuthWithMessage(..) => Code::AppleRefused,
                    SideloadError::DeveloperError(1100, _) => Code::NeedsSignIn,
                    SideloadError::DeveloperError(9120 | 9401, _) => Code::AppIdLimit,
                    SideloadError::DeveloperError(7460, _) => Code::CertLimit,
                    SideloadError::InvalidBundle(_) => Code::BadIpa,
                    SideloadError::IdeviceError(e) => from_idevice(e),
                    _ => continue,
                };
                break;
            }
        }
        let detail = squeeze(&report.to_string());
        if code == Code::Other {
            if detail.contains("Not enough available app IDs") {
                code = Code::AppIdLimit;
            } else if detail.contains("error sending request") || detail.contains("dns error") {
                code = Code::NoInternet;
            }
        }
        Fail { code, detail }
    }
}

fn from_idevice(e: &idevice::IdeviceError) -> Code {
    let text = format!("{e:?}");
    if text.contains("ApplicationVerificationFailed") && text.contains("maximum number") {
        Code::DeviceAppLimit
    } else if text.contains("maximum number of installed apps") {
        Code::DeviceAppLimit
    } else if text.contains("InvalidHostID") {
        Code::PairingRefused
    } else {
        Code::Other
    }
}

impl From<idevice::IdeviceError> for Fail {
    fn from(e: idevice::IdeviceError) -> Self {
        Fail { code: from_idevice(&e), detail: squeeze(&format!("{e:?}")) }
    }
}

impl From<std::io::Error> for Fail {
    fn from(e: std::io::Error) -> Self {
        fail(Code::Other, e.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use rootcause::prelude::*;

    #[test]
    fn apple_codes_are_told_apart() {
        let of = |e: SideloadError| Fail::from(Report::from(report!(e).context("signing"))).code;
        assert_eq!(of(SideloadError::DeveloperError(7460, "".into())), Code::CertLimit);
        assert_eq!(of(SideloadError::DeveloperError(1100, "".into())), Code::NeedsSignIn);
        assert_eq!(of(SideloadError::AuthWithMessage(-29004, "".into())), Code::AppleRefused);
        assert_eq!(of(SideloadError::AuthWithMessage(-20101, "".into())), Code::WrongPassword);
        assert_eq!(of(SideloadError::InvalidBundle("x".into())), Code::BadIpa);
    }
}
