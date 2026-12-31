//! Only the pinned Xcode developer image is accepted. Never follow a path from an imported plist.
use crate::{Problem, Result};
use idevice::cryptexd::Cryptex1Assets;
use serde::Deserialize;
use sha2::{Digest, Sha384};
use std::{
    collections::HashMap,
    fs,
    path::{Component, Path},
};

#[derive(Deserialize)]
struct FileSpec {
    path: String,
    size: u64,
    sha384: String,
}
#[derive(Deserialize)]
struct ImageSpec {
    manifest: FileSpec,
    components: HashMap<String, FileSpec>,
}

impl FileSpec {
    fn read(&self, root: &Path) -> Result<Vec<u8>> {
        let mut file = root.to_owned();
        for component in Path::new(&self.path).components() {
            let Component::Normal(name) = component else {
                return Err(Problem::Image);
            };
            file.push(name);
            if file.is_symlink() {
                return Err(Problem::Image);
            }
        }
        let meta = fs::metadata(&file).map_err(|_| Problem::Image)?;
        if !meta.is_file() || meta.len() != self.size {
            return Err(Problem::Image);
        }
        let data = fs::read(file).map_err(|_| Problem::Image)?;
        if format!("{:x}", Sha384::digest(&data)) != self.sha384 {
            return Err(Problem::Image);
        }
        Ok(data)
    }
}

pub fn load(root: &Path) -> Result<Cryptex1Assets> {
    if !root.is_dir() || root.is_symlink() {
        return Err(Problem::Image);
    }
    let spec: ImageSpec =
        serde_json::from_str(include_str!("../../../Core/Resources/DeveloperImage.json"))
            .map_err(|_| Problem::Image)?;
    let manifest: plist::Dictionary =
        plist::from_bytes(&spec.manifest.read(root)?).map_err(|_| Problem::Image)?;
    let identity = idevice::tss::select_cryptex_build_identity(&manifest)
        .map_err(|_| Problem::Image)?
        .clone();
    let payload = |key: &str| spec.components.get(key).ok_or(Problem::Image)?.read(root);
    Ok(Cryptex1Assets::from_parts(
        payload("Cryptex1,GenericDmg")?,
        payload("Cryptex1,GenericTrustCache")?,
        payload("Cryptex1,CryptexInfoPlist")?,
        payload("Cryptex1,GenericVolume")?,
        identity,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn no_untrusted_paths_or_bad_manifests() {
        let dir = std::env::temp_dir();
        for path in ["../not-an-image", "/tmp", ".", "Firmware/../../../etc"] {
            let item = FileSpec {
                path: path.into(),
                size: 0,
                sha384: String::new(),
            };
            assert!(item.read(&dir).is_err());
        }
        assert!(load(&dir).is_err());
    }

    #[test]
    #[ignore = "Runs against a local Xcode Restore directory without mounting anything"]
    fn check_xcode_image() {
        let dir = std::env::var("BGI_XCODE_RESTORE").expect("local Xcode Restore directory");
        let assets = load(Path::new(&dir)).expect("valid DDI");
        assert!(assets.nonce_domain().is_ok());
        assert!(assets.cryptex1_properties().is_ok());
    }
}
