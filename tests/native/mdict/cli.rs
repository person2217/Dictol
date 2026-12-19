use std::process::Command;

use adler2::adler32_slice;

// 生成只有一个 key block 和一个 record block 的无压缩 MDX v1。
fn dictionary(entries: &[(&str, &str)]) -> Vec<u8> {
    fn block(data: &[u8]) -> Vec<u8> {
        [&[0u8; 4], &adler32_slice(data).to_be_bytes(), data].concat()
    }

    let header: Vec<u8> =
        r#"<Dictionary GeneratedByEngineVersion="1.2" Encoding="UTF-8" Encrypted="No"
            StyleSheet="1&#10;&lt;b&gt;&#10;&lt;/b&gt;"/>"#
            .encode_utf16()
            .flat_map(u16::to_le_bytes)
            .collect();
    let mut file = (header.len() as u32).to_be_bytes().to_vec();
    file.extend(&header);
    file.extend(adler32_slice(&header).to_le_bytes());

    let mut keys = Vec::new();
    let mut records = Vec::new();
    for (key, text) in entries {
        keys.extend((records.len() as u32).to_be_bytes());
        keys.extend(key.as_bytes());
        keys.push(0);
        records.extend(text.as_bytes());
    }
    let count = entries.len() as u32;
    let mut index = count.to_be_bytes().to_vec();
    for key in [entries[0].0, entries.last().unwrap().0] {
        index.push(key.len() as u8);
        index.extend(key.as_bytes());
    }
    let key_block = block(&keys);
    index.extend((key_block.len() as u32).to_be_bytes());
    index.extend((keys.len() as u32).to_be_bytes());
    for n in [1, count, index.len() as u32, key_block.len() as u32] {
        file.extend(n.to_be_bytes());
    }
    file.extend(index);
    file.extend(key_block);

    let record_block = block(&records);
    let size = record_block.len() as u32;
    for n in [1, count, 8, size, size, records.len() as u32] {
        file.extend(n.to_be_bytes());
    }
    file.extend(record_block);
    file
}

#[test]
fn lookup_can_preserve_link_records() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("links.mdx");
    let data = dictionary(&[
        ("alias", "@@@LINK=middle\r\n"),
        ("alias", "`1`附注"),
        ("broken", "@@@LINK=missing"),
        ("middle", "@@@LINK=target"),
        ("target", "释义"),
    ]);
    std::fs::write(&path, data).unwrap();
    let run = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_mdict"))
            .args(args)
            .arg(&path)
            .output()
            .unwrap()
    };
    let check = |args: &[&str], expected: &str| {
        let output = run(args);
        assert!(output.status.success(), "{args:?}: {output:?}");
        assert_eq!(output.stdout, expected.as_bytes(), "{args:?}");
    };
    check(&["-l", "alias"], "释义");
    check(&["-L", "alias"], "释义<b>附注</b>");
    check(&["--no-follow", "-l", "alias"], "@@@LINK=middle\r\n");
    check(
        &["-L", "alias", "--no-follow"],
        "@@@LINK=middle\r\n<b>附注</b>",
    );
    check(&["--lookup", "broken", "--no-follow"], "@@@LINK=missing");
    check(&["--lookup-all", "missing", "--no-follow"], "");
    assert_eq!(run(&["-l", "broken"]).status.code(), Some(1));
    assert_eq!(run(&["--no-follow", "-k", "alias"]).status.code(), Some(2));
}
