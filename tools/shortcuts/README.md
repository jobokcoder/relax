# 집중 모드 단축어

`Relax/Resources/Shortcuts/*.shortcut` 은 이 폴더의 plist 를 서명한 파일이다.
고친 뒤 다시 만들 때:

```bash
plutil -convert binary1 "집중 켜기.plist" -o /tmp/on.shortcut
shortcuts sign --mode anyone --input /tmp/on.shortcut --output "../../Relax/Resources/Shortcuts/Relax 집중 켜기.shortcut"
```

(끄기도 같은 방법. 파일 이름이 단축어 이름이 된다.)
