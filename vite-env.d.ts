/// <reference types="vite/client" />

interface ImportMetaEnv {
  // dodaj svoje ako imaš
}

declare module "*.json" {
  const value: any;
  export default value;
}