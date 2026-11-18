# ChatGPT 이미지 편집 요청 (언어별, 사진 한 장당 새 대화 한 번)

공통 원칙: 글씨만 바꾸고 나머지(배치, 색, 아이콘, 슬라이더 80%, 스위치 초록, 모서리, 이미지 크기·비율)는 그대로.

## 사진 1 (source-search-ko.jpg) — 검색 결과
Edit the attached iPhone Settings screenshot. Change ONLY the text, translating it from Korean to <LANGUAGE>. Keep everything else pixel-identical: layout, colors, icons, rounded cards, search bar, caret, image size and aspect ratio (do not crop, pad, or resize).
- Row 1 title "화이트 밸런스 잠금" and subtitle "카메라 → 비디오 녹화": translate as iOS would show them in <LANGUAGE>.
- Row 2 title "화이트 포인트 줄이기" -> "<white_point_title>"
- Row 2 subtitle "손쉬운 사용 → 디스플레이 및 텍스트 크기" -> "<path_subtitle>"
- Search field text "화이트" -> "<search_typed>"
Use exactly the quoted strings; do not invent other text. Use iOS system font style for the script.

## 사진 2 (source-slider-ko.jpg) — 슬라이더
Same rules. Change ONLY:
- Title "화이트 포인트 줄이기" -> "<white_point_title>"
- Footnote "밝은 색상의 강도가 줄어듭니다." -> translate as iOS would show "Reduces the intensity of bright colors." in <LANGUAGE>
Keep "80%", the green switch and the blue slider exactly as they are.

## 확인할 것 (받은 뒤)
1. 비율/크기: 원본 900x484, 900x297과 같은지. 다르면 원본 비율로 자르기/맞추기.
2. 글자 깨짐, 오타(특히 hi/th/ar). 표에 적은 문자열과 글자 단위로 대조.
3. 한글이 남지 않았는지.
