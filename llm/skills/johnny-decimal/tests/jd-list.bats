#!/usr/bin/env bats

load test_helper

@test "list areas (no args, porcelain)" {
    run_script jd-list.sh --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"00-09 System"* ]] || false
    [[ "$output" == *"20-29 Finances"* ]] || false
    [[ "$output" == *"90-99 Reference"* ]] || false
}

@test "list categories in area" {
    run_script jd-list.sh 20-29 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"21 Banks"* ]] || false
    [[ "$output" == *"24 Taxes"* ]] || false
}

@test "list subcategories in category" {
    run_script jd-list.sh 21 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"21.10 Alliant"* ]] || false
    [[ "$output" == *"21.11 Wells Fargo"* ]] || false
}

@test "list files in ID" {
    touch "$JD_ROOT/20-29 Finances/21 Banks/21.10 Alliant Credit Union/statement.pdf"
    run_script jd-list.sh 21.10 --porcelain
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"21.10 Alliant Credit Union"* ]] || false
}

@test "invalid query fails" {
    run_script jd-list.sh "not-valid"
    [[ "$status" -ne 0 ]] || false
}
