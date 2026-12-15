#!/usr/bin/env bats

load test_helper

@test "move single file" {
    touch "$TEST_TEMP/doc.pdf"
    run_script jd-move.sh "$TEST_TEMP/doc.pdf" 21.10 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"21.10 Alliant Credit Union/doc.pdf" ]] || false
    [[ -f "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/doc.pdf" ]] || false
    [[ ! -e "$TEST_TEMP/doc.pdf" ]] || false
}

@test "move multiple files (glob)" {
    touch "$TEST_TEMP/a.pdf" "$TEST_TEMP/b.pdf" "$TEST_TEMP/c.pdf"
    run_script jd-move.sh "$TEST_TEMP/a.pdf" "$TEST_TEMP/b.pdf" "$TEST_TEMP/c.pdf" 00.01 --porcelain
    [[ "$status" -eq 0 ]] || false
    local dest="$JD_ROOT/00-09 System/00 System/00.01 Inbox for System"
    [[ -f "$dest/a.pdf" ]] || false
    [[ -f "$dest/b.pdf" ]] || false
    [[ -f "$dest/c.pdf" ]] || false
}

@test "move with --name renames" {
    touch "$TEST_TEMP/scan.pdf"
    run_script jd-move.sh "$TEST_TEMP/scan.pdf" 21.10 --name statement.pdf --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"statement.pdf" ]] || false
    [[ -f "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/statement.pdf" ]] || false
}

@test "--name with multiple sources fails" {
    touch "$TEST_TEMP/a.pdf" "$TEST_TEMP/b.pdf"
    run_script jd-move.sh "$TEST_TEMP/a.pdf" "$TEST_TEMP/b.pdf" 21.10 --name foo.pdf
    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"single source"* ]] || false
}

@test "move into --subdir" {
    touch "$TEST_TEMP/cover.jpg"
    run_script jd-move.sh "$TEST_TEMP/cover.jpg" 91.10 --subdir Bolos/covers --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ -f "$JD_ROOT/90-99 Reference/91 Library/91.10 Books/Bolos/covers/cover.jpg" ]] || false
}

@test "refuses to overwrite without --force" {
    touch "$TEST_TEMP/doc.pdf"
    touch "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/doc.pdf"
    run_script jd-move.sh "$TEST_TEMP/doc.pdf" 21.10
    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"already exists"* ]] || false
}

@test "overwrites with --force" {
    echo "new" > "$TEST_TEMP/doc.pdf"
    echo "old" > "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/doc.pdf"
    run_script jd-move.sh --force "$TEST_TEMP/doc.pdf" 21.10 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/doc.pdf")" == "new" ]] || false
}

@test "dry-run does not move" {
    touch "$TEST_TEMP/doc.pdf"
    run_script jd-move.sh --dry-run "$TEST_TEMP/doc.pdf" 21.10
    [[ "$status" -eq 0 ]] || false
    [[ -f "$TEST_TEMP/doc.pdf" ]] || false
    [[ "$output" == *"Would move"* ]] || false
}

@test "missing source fails" {
    run_script jd-move.sh "$TEST_TEMP/nope.pdf" 21.10
    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"not found"* ]] || false
}

@test "invalid ID fails" {
    touch "$TEST_TEMP/doc.pdf"
    run_script jd-move.sh "$TEST_TEMP/doc.pdf" "bad"
    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"Invalid ID"* ]] || false
}
