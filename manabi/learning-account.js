(() => {
  "use strict";

  const endpoint = "https://ctyzaihzltcncspujmnb.supabase.co";
  const clientKey = "sb_publishable_iMRH0X5OmCc3yy7BkNMAgg_HTKChfT1";
  const sdkURL = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.89.0/dist/umd/supabase.js";
  const sdkIntegrity = "sha384-sddcMIX7Ar6auuLM3TihDPYO6uOeMYsjtmZKfi8V83eeqdFWdnpAtk90odEwbXjh";
  const store = (key, value) => {
    try { localStorage.setItem(key, JSON.stringify(value)); } catch {}
  };
  const read = key => {
    try { return JSON.parse(localStorage.getItem(key)); } catch { return null; }
  };

  let client;
  let accountID;
  let config;
  let storageKey;
  let outboxKey;
  let pending = {};
  let queue = Promise.resolve();
  let status;

  function loadSDK() {
    return new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = sdkURL;
      script.integrity = sdkIntegrity;
      script.crossOrigin = "anonymous";
      const timeout = setTimeout(() => reject(new Error("SDK timeout")), 5000);
      script.onload = () => { clearTimeout(timeout); resolve(); };
      script.onerror = () => { clearTimeout(timeout); reject(new Error("SDK unavailable")); };
      document.head.append(script);
    });
  }

  function setMessage(text) {
    status.textContent = text;
  }

  function renderAccountBar() {
    const bar = document.getElementById("learning-account");
    bar.innerHTML = `<div class="learning-account-links"><nav aria-label="関連ページ">
      <a href="./">← コース選択</a><a href="../contact.html">お問い合わせ</a>
      </nav>
      <details><summary>アカウント</summary>
        <p>アプリと同じ方法でログインすると、クリアした課題と最高成績を引き継げます。教材のポイントはアプリのポイントと別です。</p>
        <p data-account-status role="status"></p>
        <div data-account-actions></div>
        <p><a class="learning-privacy" href="../privacy.html">プライバシーポリシー</a></p>
      </details></div>`;
    status = bar.querySelector("[data-account-status]");
    return bar.querySelector("[data-account-actions]");
  }

  function setAccountActions(actions) {
    if (!client) {
      setMessage("ログインは現在利用できません。このブラウザだけで続けられます。");
      return;
    }
    if (accountID) {
      actions.innerHTML = '<button type="button">ログアウト</button>';
      actions.firstElementChild.onclick = async () => {
        await queue;
        const { error } = await client.auth.signOut({ scope: "local" });
        if (error) setMessage("ログアウトできませんでした。");
        else location.reload();
      };
      return;
    }
    setMessage("ゲスト利用中。記録はこのブラウザに保存されます。");
    if (location.search || location.hash) actions.closest("details").open = true;
    actions.innerHTML = `<form>
      <label>メールアドレス<input type="email" name="email" required autocomplete="username"></label>
      <label>パスワード<input type="password" name="password" required autocomplete="current-password"></label>
      <button type="submit">ログイン</button>
      </form><div data-social-logins></div>`;
    const form = actions.querySelector("form");
    form.addEventListener("submit", async event => {
      event.preventDefault();
      const button = form.querySelector("button");
      button.disabled = true;
      setMessage("ログインしています…");
      try {
        const values = new FormData(form);
        const { error } = await client.auth.signInWithPassword({
          email: String(values.get("email")).trim(),
          password: String(values.get("password")),
        });
        if (error) setMessage("ログインできませんでした。アプリで使っているログイン方法を確認してください。");
        else location.reload();
      } catch {
        setMessage("通信できませんでした。もう一度お試しください。");
      } finally {
        button.disabled = false;
      }
    });
    addSocialLogins(actions.querySelector("[data-social-logins]"));
  }

  async function addSocialLogins(container) {
    try {
      const response = await fetch(endpoint + "/auth/v1/settings", {
        headers: { apikey: clientKey }, signal: AbortSignal.timeout(5000),
      });
      if (!response.ok) return;
      const { external = {} } = await response.json();
      for (const [provider, name] of [["google", "Google"], ["apple", "Apple"]]) {
        if (!external[provider]) continue;
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = name + "でログイン";
        button.addEventListener("click", async () => {
          button.disabled = true;
          try {
            const redirectTo = location.origin + location.pathname;
            const { error } = await client.auth.signInWithOAuth({ provider, options: { redirectTo } });
            if (error) setMessage("ログイン画面を開けませんでした。");
          } catch {
            setMessage("ログイン画面を開けませんでした。");
          } finally {
            button.disabled = false;
          }
        });
        container.append(button);
      }
    } catch {
      // Email login remains available if provider settings cannot be fetched.
    }
  }

  function scheduleSync(restore = false) {
    if (!accountID) return Promise.resolve();
    queue = queue.then(async () => {
      try {
        const batch = { ...pending };
        if (Object.keys(batch).length) {
          const { error } = await client.rpc("pf_save_learning_progress", {
            p_user_id: accountID, p_course: config.course, p_results: batch,
          }).abortSignal(AbortSignal.timeout(5000));
          if (error) throw error;
          for (const [id, score] of Object.entries(batch)) {
            if (pending[id] === score) delete pending[id];
          }
          store(outboxKey, pending);
        }
        if (restore) {
          const { data, error } = await client.from("pf_learning_progress")
            .select("lesson_id,score").eq("user_id", accountID).eq("course", config.course)
            .abortSignal(AbortSignal.timeout(5000));
          if (error) throw error;
          config.restoreProgress(data);
        }
        setMessage("ログイン中。クリアの記録をこのアカウントに保存します。");
      } catch {
        setMessage("アカウントへの同期を待っています。このブラウザの記録は残っています。");
      }
    });
    return queue;
  }

  window.PFLearning = {
    async start(options) {
      config = options;
      const actions = renderAccountBar();
      if (window.isSecureContext && /^https?:$/.test(location.protocol)) {
        try {
          await loadSDK();
          client = window.supabase.createClient(endpoint, clientKey, {
            auth: { flowType: "pkce", storageKey: "positivefinger-learning-auth" },
          });
          const { data } = await client.auth.getSession();
          accountID = data?.session?.user?.id;
        } catch {
          client = undefined;
        }
      }
      storageKey = accountID ? options.storageKey + ":" + accountID : options.storageKey;
      outboxKey = storageKey + ":pending-completions";
      pending = accountID ? read(outboxKey) ?? {} : {};
      options.loadLocal(read(storageKey));
      setAccountActions(actions);
      if (accountID) {
        setMessage("クリアの記録を読み込んでいます…");
        await scheduleSync(true);
        window.addEventListener("online", () => scheduleSync());
      }
      if (client) {
        client.auth.onAuthStateChange((event, session) => {
          if (event !== "INITIAL_SESSION" && session?.user?.id !== accountID) location.reload();
        });
      }
      options.render();
    },

    save(state) {
      if (storageKey) store(storageKey, state);
    },

    complete(id, score) {
      if (!accountID) return;
      pending[id] = Math.max(pending[id] ?? 0, score);
      store(outboxKey, pending);
      return scheduleSync();
    },

    reset() {
      if (!accountID) return Promise.resolve(true);
      const result = queue.then(async () => {
        try {
          const { error } = await client.from("pf_learning_progress").delete()
            .eq("user_id", accountID).eq("course", config.course)
            .abortSignal(AbortSignal.timeout(5000));
          if (error) throw error;
          pending = {};
          store(outboxKey, pending);
          setMessage("このコースのクリア記録をリセットしました。");
          return true;
        } catch {
          setMessage("記録をリセットできませんでした。通信環境を確認してください。");
          status.closest("details").open = true;
          return false;
        }
      });
      queue = result.then(() => {});
      return result;
    },
  };
})();
