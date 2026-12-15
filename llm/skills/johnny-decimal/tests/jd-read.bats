#!/usr/bin/env bats

load test_helper

@test "read existing note" {
    echo "# 21.10 Alliant" > "$JDEX_PATH/21.10.md"
    echo "" >> "$JDEX_PATH/21.10.md"
    echo "Some content" >> "$JDEX_PATH/21.10.md"
    run_script jd-read.sh 21.10
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"Some content"* ]] || false
}

@test "porcelain outputs file path" {
    echo "content" > "$JDEX_PATH/21.10.md"
    run_script jd-read.sh 21.10 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "$JDEX_PATH/21.10.md" ]] || false
}

@test "missing note warns but succeeds" {
    run_script jd-read.sh 21.10
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"No notes found"* ]] || false
}

@test "invalid ID fails" {
    run_script jd-read.sh "bad"
    [[ "$status" -ne 0 ]] || false
}
