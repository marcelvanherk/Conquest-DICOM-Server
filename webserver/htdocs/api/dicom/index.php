<?php
// mvh 20260903: Use squote instead of escapeshellarg; implemented checkaccess
// mvh 20260904: checkaccess is run remotely
// mvh 20260909: script access control also blocks any scripts passed to commands
// mvh 20261104: escapeshellarg for Linux; wado access controls DicomWeb read (Marek Figielski, vanilla pl)
// mvh 20261218: Also check $_POST['script'] for checkaccess('script') (mmd U15)

    require_once 'Router.php';
    include 'config.php';

    function squote($val) {
      include 'config.php';
      // sh expands $() `` \ in ""; single-quote
      if (PHP_OS_FAMILY != 'Windows') return escapeshellarg($val);
      $t = str_replace('"', $quote, $val);    
      return '"' . $t . '"';
    }

    function rquote($val) {
      if(strstr($val, ']=]')) return 'INVALID';
      return '[=[' . $val . ']=]';
    }
  
    function checkaccess($item) {
      include 'config.php';
      ob_start();
      passthru($exe . ' ' . squote('--checkaccess:' . $item . ',' . $_SERVER["REMOTE_ADDR"]));
      $var = ob_get_contents();
      ob_end_clean();
      return $var=='1';
    }
        
    if ($wplogin) {
      if (!defined("DISABLE_WP_CRON")) define( 'DISABLE_WP_CRON', true );
      if (!defined("WP_PLUGIN_DIR"))   define( 'WP_PLUGIN_DIR', 'xxx' );
      require_once('./wp-blog-header.php');
      if ( !is_user_logged_in() ) return;
    }
    if ($userlogin) {
      include('singlefilelogin.php');
      if (!$application->getUserLoginStatus())
        die();
    
      // redirect page to clear just posted login data (username and password)
      if (!empty($_POST['user_password'])) {
        unset($_POST);
        header("Location: ".$_SERVER['REQUEST_URI']);
        exit;
      }
    }
    
    function CGI($name, $default) {
       $t = parse_url($_SERVER["REQUEST_URI"]);
       $s = array();
       if (array_key_exists("query", $t))
         parse_str($t["query"], $s);
       if ($name=='') return $s;
       $output = $default;
       if (array_key_exists($name, $s)) {
	 $output = $s[$name];
       }
       return $output;
    }
    
    // Create a Router
    $router = new \Bramus\Router\Router();
    
    // 404 Handler
    $router->set404(function () {
        header($_SERVER['SERVER_PROTOCOL'] . ' 404 Not Found');
        echo 'Item not found!';
    });

    //preflight
    $router->options('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)$', function ($st, $se,$sop) {
       header('Access-Control-Allow-Headers: *');
       header('Access-Control-Allow-Origin: *');
       header('Content-Type: multipart/related');
    });

    $router->options('/.*', function () {
       header('Access-Control-Allow-Headers: *');
       header('Access-Control-Allow-Origin: *');
    });

    $router->options('/$', function () {
       header('Access-Control-Allow-Origin: *');
       header('Access-Control-Allow-Headers: *');
       header('Content-Type: application/json');
       $res = 
<<<EOD
    <resources base="http://api/dicom">  
      <resource path="">  
      </resource>  
      <resource path="wadouri">  
      </resource>  
      <resource path="rs">  
      </resource>  
    </resources>
EOD;
       echo $res;
    });

    // Static route: / (homepage)
    $router->get('/$', function () {
        echo 'Conquest DICOM api; partially supports wado-rs, wado-uri and qido-rs';
    });

    // Static route: /wadouri
    $router->get('/wadouri$', function () {
       include 'wado.php';
    });

    // query all studies
    $router->get('/rs/studies$', function () {
       include 'qido.php';
       $output = CGI('', '');
       querystudies($output);
    });

    // query series of a study
    $router->get('/rs/studies/([0-9%.]+)/series$', function ($st) {
       include 'qido.php';
       $output = CGI('', '');
       queryseries($st, $output);
    });

    // query all series
    $router->get('/rs/series$', function () {
       include 'qido.php';
       $output = CGI('', '');
       queryseries('', $output);
    });

    // query instances of series
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances$', function ($st, $se) {
       include 'qido.php';
       $output = CGI('', '');
       queryinstances($st, $se, $output);
    });

    // query all instances
    $router->get('/rs/instances$', function () {
       include 'qido.php';
       $output = CGI('', '');
       queryinstances('', '', $output);
    });

    // metadata of a study
    $router->get('/rs/studies/([0-9%.]+)/metadata', function ($st) {
       include 'qido.php';
       getmetadata($st,'','');
    });

    // metadata of a series
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/metadata$', function ($st,$se) {
       include 'qido.php';
       getmetadata($st,$se,'');
    });

    // metadata of an instance
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/metadata$', function ($st,$se,$sop) {
       include 'qido.php';
       getmetadata($st,$se,$sop);
    });

    // single frame (binary pixel data)
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/frames/([0-9%.]+)$', function ($st,$se,$sop,$fr) {
       include 'qido.php';
       getframe($st,$se,$sop,$fr);
    });

    // dicom instance
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)$', function ($st,$se,$sop) {
       include 'qido.php';
       getinstances($st,$se,$sop);
    });

    // dicom instances of series
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)$', function ($st,$se) {
       include 'qido.php';
       getinstances($st,$se,'');
    });

    // dicom instances of study
    $router->get('/rs/studies/([0-9%.]+)$', function ($st) {
       include 'qido.php';
       getinstances($st,'','');
    });

    // post instance(s)
    $router->post('/rs/studies$', function () {
       if (!checkaccess('stow')) return false;
       include 'posters.php';
       poststow();
    });

    // thumbnail of a frame
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/thumbnail/frames/([0-9]+)$', function ($st,$se,$sop,$fr) {
       include 'qido.php';
       thumbnail($st,$se,$sop,$fr,128);
    });

    // thumbnail of an image
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/thumbnail$', function ($st,$se,$sop) {
       include 'qido.php';
       thumbnail($st,$se,$sop,0,128);
    });

    // thumbnail for series (middle one)
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/thumbnail$', function ($st,$se) {
       include 'qido.php';
       thumbnail($st,$se,'',0,128);
    });

    // thumbnail for study (middle one)
    $router->get('/rs/studies/([0-9%.]+)/thumbnail$', function ($st) {
       include 'qido.php';
       thumbnail($st,'','',0,128);
    });
    
    //**************** non-standard api *************

    // zip an image, synchronous; script can modify (e.g. anonymise)
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/zip$', function ($st,$se,$sop) {
       if (!checkaccess('zip')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       zip($st,$se,$sop,$script);
    });

    // zip a series, synchronous; script can modify (e.g. anonymise)
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/zip$', function ($st,$se) {
       if (!checkaccess('zip')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       zip($st,$se,'',$script);
    });

    // zip a study, synchronous; script can modify (e.g. anonymise)
    $router->get('/rs/studies/([0-9%.]+)/zip$', function ($st) {
       if (!checkaccess('zip')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       zip($st,'','',$script);
    });
    
    // move an image
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/instances/([0-9%.]+)/move$', function ($st,$se,$sop) {
       if (!checkaccess('move')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       $target = CGI('target', '');
       move(null,$target,$st,$se,$sop,$script);
    });

    // move a series
    $router->get('/rs/studies/([0-9%.]+)/series/([0-9%.]+)/move$', function ($st,$se) {
       if (!checkaccess('move')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       $target = CGI('target', '');
       move(null,$target,$st,$se,'',$script);
    });

    // move a study
    $router->get('/rs/studies/([0-9%.]+)/move$', function ($st) {
       if (!checkaccess('move')) return false;
       include 'qido.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       $target = CGI('target', '');
       move(null,$target,$st,'','',$script);
    });

    // list modalities
    $router->get('/rs/modalities$', function () {
       if (!checkaccess('move')) return false;
       include 'qido.php';
       modalities();
    });

    // echo
    $router->get('/rs/modalities/(.+)$', function ($ae) {
       if (!checkaccess('move')) return false;
       include 'qido.php';
       dicomecho($ae);
    });

    // attach instance (allow importconverter style script query parameter run for each object in e.g. zip)
    $router->post('/rs/attach$', function () {
       if (!checkaccess('store')) return false;
       include 'posters.php';
       $script = CGI('script', '');
       
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       attachfile($script);
    });

    // attach instance (use lua script query parameter, let it return JSON string for response)
    $router->post('/rs/attachdicom$', function () {
       if (!checkaccess('store')) return false;
       include 'posters.php';
       $script = CGI('script', '');
       if ($script!='') if (!checkaccess('script')) return false;
       if (!empty($_POST['script'])) if (!checkaccess('script')) return false; // mmd U15
       attachdicomfile($script);
    });

    // runs a script
    $router->post('/rs/script$', function () {
       if (!checkaccess('script')) return false;
       include 'posters.php';
       runscript();
    });

    // start a script
    $router->post('/rs/startscript$', function () {
       if (!checkaccess('script')) return false;
       include 'posters.php';
       startscript();
    });

    // get (or set) a script progress (uri parameter setvalue writes the value)
    $router->get('/rs/startscript/([0-9%.]+)$', function ($uid) {
       if (!checkaccess('script')) return false;
       include 'posters.php';
       $val = CGI('setvalue', -1);
       if ($val>=0) 
         writeprogress($uid, $val);
       else
         readprogress($uid);
    });

    // require wado access on reads; decoded URI (no %-bypass), HEAD==GET
    if ($_SERVER['REQUEST_METHOD'] === 'GET' || $_SERVER['REQUEST_METHOD'] === 'HEAD') {
      $p = $router->getCurrentUri();
      if ($p === '/wadouri' || strncmp($p, '/rs/', 4) === 0) {
        if (!checkaccess('wado')) { http_response_code(403); header('Content-Type: text/plain'); echo 'Forbidden: DICOMweb read access denied'; exit; }
      }
    }

    $router->run();
