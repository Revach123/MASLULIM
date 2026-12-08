// קרנות בפיקוח הרב דביר - עמודה I ("ראד קרנות") בגליון "כשרות" בקובץ הכשרות המקומי.
let
    Nums = fnעמודת_כשרות("I")
in
    #table(type table [#"מספר קרן" = text], List.Transform(Nums, each {_}))
