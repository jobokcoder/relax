import Foundation
// build.sh 가 부른다: 첫 인자 파일을 LZFSE 로 압축해 둘째 인자 경로에 쓴다.
let args = CommandLine.arguments
let data = try Data(contentsOf: URL(fileURLWithPath: args[1])) as NSData
try data.compressed(using: .lzfse).write(to: URL(fileURLWithPath: args[2]))
