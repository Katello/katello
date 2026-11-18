import React, { useContext } from 'react';
import { capitalize, upperCase } from 'lodash';
import { translate as __ } from 'foremanReact/common/I18n';
import { Content, ContentVariants } from '@patternfly/react-core';
import ACSCreateContext from '../ACSCreateContext';
import WizardHeader from '../../../ContentViews/components/WizardHeader';
import InactiveText from '../../../ContentViews/components/InactiveText';

const ACSReview = () => {
  const {
    name, description, acsType, contentType,
    smartProxies, useHttpProxies, url, subpaths, verifySSL,
    authentication, sslCertName, sslKeyName, username,
    password, caCertName, productNames, debReleases,
    debComponents, debArchitectures,
  } = useContext(ACSCreateContext);

  return (
    <>
      <WizardHeader
        title={__('Review details')}
        description={
          <>
            {__('Review the information below and click ')}<strong>{__('Add')}</strong>{__(' to add your source. ' +
                'To edit details in previous steps, click ')}<strong>{__('Back')}</strong>{__(' or any step on the left.')
            }
          </>
        }
      />
      <Content component={ContentVariants.dl}>
        <Content component={ContentVariants.dt}>{__('Name')}</Content>
        <Content component={ContentVariants.dd}>
          {name}
        </Content>
        <Content component={ContentVariants.dt}>{__('Source type')}</Content>
        <Content component={ContentVariants.dd}>
          {acsType === 'rhui' ? upperCase(acsType) : capitalize(acsType)}
        </Content>
        <Content component={ContentVariants.dt}>{__('Description')}</Content>
        <Content component={ContentVariants.dd}>
          {description}
        </Content>
        <Content component={ContentVariants.dt}>{__('Content type')}</Content>
        <Content component={ContentVariants.dd}>
          {capitalize(contentType)}
        </Content>
        <Content component={ContentVariants.dt}>{__('Smart proxies')}</Content>
        <Content component={ContentVariants.dd}>
          {smartProxies.join(', ')}
        </Content>
        <Content component={ContentVariants.dt}>{__('Use HTTP Proxies')}</Content>
        <Content component={ContentVariants.dd}>
          {useHttpProxies ? __('Yes') : __('No')}
        </Content>
        {(acsType === 'custom' || acsType === 'rhui') &&
          <>
            <Content component={ContentVariants.dt}>
              {__('Base URL')}
            </Content>
            <Content component={ContentVariants.dd}>
              {url}
            </Content>
            {(contentType !== 'deb') ? (
              <>
                <Content component={ContentVariants.dt}>{__('Subpaths')}</Content>
                <Content component={ContentVariants.dd}>
                  {subpaths}
                </Content>
              </>
            ) : (
              <>
                <Content component={ContentVariants.dt}>{__('Distributions')}</Content>
                <Content component={ContentVariants.dd}>
                  {debReleases}
                </Content>
                <Content component={ContentVariants.dt}>{__('Components')}</Content>
                <Content component={ContentVariants.dd}>
                  {debComponents}
                </Content>
                <Content component={ContentVariants.dt}>{__('Architectures')}</Content>
                <Content component={ContentVariants.dd}>
                  {debArchitectures}
                </Content>
              </>
            )}
            <Content component={ContentVariants.dt}>{__('Verify SSL')}</Content>
            <Content component={ContentVariants.dd}>
              {verifySSL ? __('Yes') : __('No')}
            </Content>
            <Content component={ContentVariants.dt}>{__('SSL CA certificate')}</Content>
            <Content component={ContentVariants.dd}>
              {caCertName}
            </Content>
            {authentication === 'manual' && (
              <>
                <Content
                  component={ContentVariants.dt}
                >{__('Authentication type')}
                </Content>
                <Content component={ContentVariants.dd}>
                  {__('Manual')}
                </Content>
                <Content component={ContentVariants.dt}>{__('Username')}</Content>
                <Content component={ContentVariants.dd}>
                  {username}
                </Content>
                <Content component={ContentVariants.dt}>{__('Password')}</Content>
                <Content component={ContentVariants.dd}>
                  {password.length > 0 ? '••••••••' : <InactiveText text={__('N/A')} />}
                </Content>
              </>
            )}
            {authentication === 'content_credentials' && (
              <>
                <Content
                  component={ContentVariants.dt}
                >{__('Authentication type')}
                </Content>
                <Content component={ContentVariants.dd}>
                  {__('Content credential')}
                </Content>
                <Content component={ContentVariants.dt}>{__('SSL client certificate')}</Content>
                <Content component={ContentVariants.dd}>
                  {sslCertName}
                </Content>
                <Content component={ContentVariants.dt}>{__('SSL client key')}</Content>
                <Content component={ContentVariants.dd}>
                  {sslKeyName}
                </Content>
              </>
            )}
          </>
          }
        {acsType === 'simplified' &&
          <>
            <Content component={ContentVariants.dt}>{__('Products')}</Content>
            <Content component={ContentVariants.dd}>
              {productNames.join(', ')}
            </Content>
          </>
          }
      </Content>
    </>
  );
};

export default ACSReview;
