// FileList_GitHub - הדוח האחרון לכל חברה ולכל סוג, ישירות מהריפו ב-GitHub.
// קריאת API אחת לרשימת הקבצים תחת reports/, והקבצים עצמם מ-raw.githubusercontent.com.
let
    S       = הגדרות,
    Auth    = if S[Token] = "" then [] else [Authorization = "Bearer " & S[Token]],
    RawBase = "https://raw.githubusercontent.com/" & S[Owner] & "/" & S[Repo] & "/" & S[Branch] & "/",
    Tree = Json.Document(Web.Contents(
        "https://api.github.com/repos/" & S[Owner] & "/" & S[Repo] & "/git/trees/" & S[Branch] & ":reports?recursive=1",
        [Headers = [Accept = "application/vnd.github+json"] & Auth])),
    Blobs = List.Select(Tree[tree], (b) => b[type] = "blob"),
    Files = Table.FromRecords(List.Transform(Blobs, (b) =>
                let p = "reports/" & b[path] in
                [Name = List.Last(Text.Split(p, "/")), Path = p, Modified = null])),
    WithContent = Table.AddColumn(Files, "Content", each Web.Contents(RawBase & [Path], [Headers = Auth]), type binary)
in
    fnבחירת_דוחות(WithContent)
