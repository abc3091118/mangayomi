import Foundation

enum BackgroundDownloadRetryGlitch {
  static func shouldRetry(attempts: Int, status: Int? = nil, error: NSError? = nil) -> Bool {
    guard attempts < 2 else { return false }
    if let status { return [408, 429, 500, 502, 503, 504].contains(status) }
    guard let error, error.domain == NSURLErrorDomain else { return false }
    return [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost, NSURLErrorNotConnectedToInternet,
      NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed].contains(error.code)
  }
}
